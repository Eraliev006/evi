import Foundation
import Synchronization
import Testing
@testable import Evi

@Suite struct AuthenticatedChatTests {
    private func transport() -> URLSession {
        let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: c)
    }
    private func finish(_ chat: ChatModel) async throws {
        for _ in 0..<300 where chat.isThinking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!chat.isThinking)
    }
    @Test func bearerRetryAndExpiryPreserveDraftWithoutAutomaticReplay() async throws {
        let defaults = TestDefaults(), settings = defaults.makeSettings()
        defer { defaults.clear() }
        let status = Mutex(503), user = UUID()
        let auth = StubURLProtocol.serve { request in
            if request.url?.path() == "/auth/verify-code" {
                return (200, Data("{\"sessionToken\":\"fixture-token\",\"user\":{\"id\":\"\(user)\",\"email\":\"fixture@example.com\"},\"expiresAt\":\"2027-01-01T00:00:00Z\"}".utf8))
            }
            return (200, Data("{\"userId\":\"\(user)\",\"sessionId\":\"\(UUID())\"}".utf8))
        }
        let server = StubURLProtocol.serveChat(id: "fixture-chat") { _ in
            let s = status.withLock { $0 }
            return (s, Data(s == 200 ? #"{"role":"assistant","content":"fixture reply"}"#.utf8 : #"{"message":"temporarily unavailable"}"#.utf8))
        }
        settings.authURL = "http://\(auth)"; settings.serverURL = "http://\(server)"
        let storage = MemorySessionStorage()
        let session = AuthSession(settings: settings, storage: storage, transport: transport())
        settings.authSession = session
        await session.restore()
        try await session.signIn(email: "fixture@example.com", code: "123456")
        let chat = ChatModel(settings: settings)
        chat.draft = "first draft"; chat.submit(); try await finish(chat)
        #expect(session.phase == .signedIn); #expect(storage.saved != nil)
        #expect(chat.serverChatId == "fixture-chat")
        let first = try #require(StubURLProtocol.requests(to: server).last)
        status.withLock { $0 = 200 }
        chat.retry(); try await finish(chat)
        let replay = try #require(StubURLProtocol.requests(to: server).last)
        #expect(first.value(forHTTPHeaderField: "Idempotency-Key") == replay.value(forHTTPHeaderField: "Idempotency-Key"))
        #expect(chat.messages.last?.content == "fixture reply")
        #expect(StubURLProtocol.requests(to: server).allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token" })
        status.withLock { $0 = 401 }
        chat.draft = "unsent after expiry"; chat.submit(); try await finish(chat)
        #expect(session.phase == .signedOut); #expect(storage.saved == nil)
        #expect(chat.draft == "unsent after expiry"); #expect(chat.messages.last?.content == "unsent after expiry"); #expect(chat.serverChatId == "fixture-chat")
        let count = StubURLProtocol.requests(to: server).count
        try await session.signIn(email: "fixture@example.com", code: "123456")
        #expect(chat.draft == "unsent after expiry"); #expect(!chat.isThinking)
        let expiredRequest = try #require(StubURLProtocol.requests(to: server).last)
        status.withLock { $0 = 200 }
        chat.submit()
        // Send is a deliberate user action; no request was launched by signIn itself.
        try await finish(chat)
        #expect(StubURLProtocol.requests(to: server).count == count + 1)
        let resumed = try #require(StubURLProtocol.requests(to: server).last)
        #expect(resumed.value(forHTTPHeaderField: "Idempotency-Key") == expiredRequest.value(forHTTPHeaderField: "Idempotency-Key"))
        #expect(chat.messages.filter { $0.content == "unsent after expiry" }.count == 1)
    }
    @Test func changingServerClearsAccountAndNeverSendsToNewHost() async throws {
        let defaults = TestDefaults(), settings = defaults.makeSettings(), user = UUID()
        defer { defaults.clear() }
        let host = StubURLProtocol.serve { _ in
            (200, Data("{\"userId\":\"\(user)\",\"sessionId\":\"\(UUID())\"}".utf8))
        }
        let other = StubURLProtocol.serve { _ in (500, Data()) }
        settings.authURL = "http://\(host)"
        let storage = MemorySessionStorage(SessionCredential(token: "fixture-token", userID: user,
            email: "fixture@example.com", authURL: URL(string: settings.authURL)!, serverURL: settings.serverBaseURL))
        let session = AuthSession(settings: settings, storage: storage, transport: transport()); settings.authSession = session
        await session.restore()
        let chat = ChatModel(settings: settings); chat.draft = "private"
        let stale = ChatClient(baseURL: settings.serverBaseURL, credential: try session.grant(for: settings.serverBaseURL), authSession: session)
        settings.serverURL = "http://\(other)"
        #expect(chat.draft.isEmpty); #expect(!chat.canSend)
        await #expect(throws: ChatClient.ChatError.unauthorized) { try await stale.createChat() }
        chat.submit()
        #expect(StubURLProtocol.requests(to: other).isEmpty)
    }
    @Test func logoutCancelsLateChatCreationAndClearsApprovals() async throws {
        let defaults = TestDefaults(), settings = defaults.makeSettings(), user = UUID()
        defer { defaults.clear() }
        let started = Mutex(false), release = Mutex(false)
        let auth = StubURLProtocol.serve { request in
            if request.url?.path() == "/auth/logout" { return (204, Data()) }
            return (200, Data("{\"userId\":\"\(user)\",\"sessionId\":\"\(UUID())\"}".utf8))
        }
        let server = StubURLProtocol.serve { _ in
            started.withLock { $0 = true }
            while !release.withLock({ $0 }) { Thread.sleep(forTimeInterval: 0.005) }
            return (201, Data(#"{"id":"late-chat"}"#.utf8))
        }
        settings.authURL = "http://\(auth)"; settings.serverURL = "http://\(server)"
        let storage = MemorySessionStorage(SessionCredential(token: "fixture-token", userID: user, email: "fixture@example.com", authURL: URL(string: settings.authURL)!, serverURL: settings.serverBaseURL))
        let session = AuthSession(settings: settings, storage: storage, transport: transport()); settings.authSession = session
        let store = ChatStore(settings: settings)
        await session.restore()
        let chat = try #require(store.chats.first)
        store.requestApproval(Approval(chatID: chat.id, chatTitle: "private", command: "fixture", reason: "fixture", directory: "/fixture"))
        chat.draft = "private"; chat.submit()
        for _ in 0..<300 where !started.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(started.withLock { $0 })
        // The URLProtocol stub serializes startLoading. Release it before the logout HTTP request.
        let task = Task { await session.logout() }
        await Task.yield(); release.withLock { $0 = true }; await task.value
        try await Task.sleep(for: .milliseconds(30))
        #expect(chat.messages.isEmpty); #expect(chat.serverChatId == nil); #expect(chat.draft.isEmpty)
        #expect(store.approvals.isEmpty); #expect(storage.saved == nil); #expect(session.notice == nil)
    }
}
