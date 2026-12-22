import Foundation
import Synchronization
import Testing
@testable import Evi

final class MemorySessionStorage: SessionStorage {
    var saved: SessionCredential?
    var failsWrite = false
    init(_ saved: SessionCredential? = nil) { self.saved = saved }
    func read() throws -> SessionCredential? { saved }
    func write(_ credential: SessionCredential) throws {
        if failsWrite { throw URLError(.cannotWriteToFile) }; saved = credential
    }
    func delete() throws { saved = nil }
}

@Suite struct AuthSessionTests {
    private func transport() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }
    private func fixture(status: Int = 200, user: UUID = UUID()) -> (TestDefaults, AppSettings, MemorySessionStorage, AuthSession) {
        let defaults = TestDefaults(), settings = defaults.makeSettings()
        let host = StubURLProtocol.serve { _ in
            (status, Data("{\"userId\":\"\(user)\",\"sessionId\":\"\(UUID())\"}".utf8))
        }
        settings.authURL = "http://\(host)"
        settings.serverURL = "http://chat.stub.test:9000"
        let storage = MemorySessionStorage(SessionCredential(token: "fixture-token", userID: user,
            email: "fixture@example.com", authURL: URL(string: settings.authURL)!, serverURL: settings.serverBaseURL))
        let session = AuthSession(settings: settings, storage: storage, transport: transport())
        settings.authSession = session
        return (defaults, settings, storage, session)
    }
    @Test func restartRestoresAndValidatesWithoutSending() async throws {
        let (defaults, settings, storage, session) = fixture()
        defer { defaults.clear() }
        await session.restore()
        #expect(session.phase == .signedIn)
        #expect(try session.grant(for: settings.serverBaseURL).token == "fixture-token")
        let next = AuthSession(settings: settings, storage: storage, transport: transport())
        await next.restore()
        #expect(next.phase == .signedIn)
        #expect(storage.saved != nil)
    }
    @Test func unavailableRetainsCredentialAndUnauthorizedDeletesIt() async {
        for status in [401, 503] {
            let (defaults, settings, storage, session) = fixture(status: status)
            defer { withExtendedLifetime(settings) {}; defaults.clear() }
            await session.restore()
            #expect(session.phase == (status == 401 ? .signedOut : .unavailable))
            #expect((storage.saved == nil) == (status == 401))
        }
    }
    @Test func networkFailureRetainsCredentialAndRetryRecovers() async {
        let ready = Mutex(false), user = UUID()
        let host = StubURLProtocol.serve { _ in
            guard ready.withLock({ $0 }) else { throw URLError(.notConnectedToInternet) }
            return (200, Data("{\"userId\":\"\(user)\",\"sessionId\":\"\(UUID())\"}".utf8))
        }
        let defaults = TestDefaults(), settings = defaults.makeSettings()
        defer { defaults.clear() }
        settings.authURL = "http://\(host)"
        let storage = MemorySessionStorage(SessionCredential(token: "fixture-token", userID: user, email: "fixture@example.com", authURL: URL(string: settings.authURL)!, serverURL: settings.serverBaseURL))
        let session = AuthSession(settings: settings, storage: storage, transport: transport())
        await session.restore()
        #expect(session.phase == .unavailable); #expect(storage.saved != nil)
        ready.withLock { $0 = true }
        await session.retryRestore()
        #expect(session.phase == .signedIn)
    }
    @Test func endpointChangesNeverForwardCredential() async throws {
        let (defaults, settings, storage, session) = fixture()
        defer { defaults.clear() }
        await session.restore()
        #expect(throws: ChatClient.ChatError.unauthorized) { try session.grant(for: URL(string: "http://other.example")!) }
        settings.serverURL = "http://other.example:9000"
        #expect(session.phase == .signedOut); #expect(storage.saved == nil)
        #expect(throws: ChatClient.ChatError.unauthorized) { try session.grant(for: settings.serverBaseURL) }
    }
    @Test func changedAuthAndMismatchedRestoredIdentityAreRejected() async {
        let (defaults, settings, storage, session) = fixture()
        defer { defaults.clear() }
        settings.authURL = "http://changed.example:8081"
        #expect(storage.saved == nil)
        await session.restore()
        #expect(session.phase == .signedOut)
        let other = MemorySessionStorage(SessionCredential(token: "fixture-token", userID: UUID(), email: "other@example.com", authURL: URL(string: settings.authURL)!, serverURL: settings.serverBaseURL))
        let next = AuthSession(settings: settings, storage: other, transport: transport())
        settings.authURL = "http://different.example:8081"
        await next.restore()
        #expect(next.phase == .signedOut); #expect(other.saved == nil)
    }
    @Test func logoutClearsAllModelsIncludingQuickAndNotch() async throws {
        let (defaults, settings, storage, session) = fixture()
        defer { defaults.clear() }
        await session.restore()
        let models = (0..<3).map { _ in ChatModel(settings: settings) }
        models.forEach { $0.draft = "private draft" }
        await session.logout()
        #expect(session.phase == .signedOut); #expect(storage.saved == nil)
        #expect(models.allSatisfy { $0.draft.isEmpty && $0.messages.isEmpty && $0.serverChatId == nil && !$0.canSend })
        let request = try #require(StubURLProtocol.requests(to: URL(string: settings.authURL)!.host()!).last)
        #expect(request.url?.path() == "/auth/logout")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token")
        #expect(session.notice != nil) // fixture returns200 instead of204: remote success is not claimed.
    }
    @Test func expiredSessionKeepsDraftOnlyForSameAccountWithoutAutoSend() async throws {
        let user = UUID(), account = Mutex<UUID>(UUID())
        account.withLock { $0 = user }
        let host = StubURLProtocol.serve { _ in
            let id = account.withLock { $0 }
            return (200, Data("{\"sessionToken\":\"new-fixture-token\",\"user\":{\"id\":\"\(id)\",\"email\":\"fixture@example.com\"},\"expiresAt\":\"2027-01-01T00:00:00Z\"}".utf8))
        }
        let defaults = TestDefaults(), settings = defaults.makeSettings()
        defer { defaults.clear() }
        settings.authURL = "http://\(host)"
        let storage = MemorySessionStorage()
        let session = AuthSession(settings: settings, storage: storage, transport: transport())
        settings.authSession = session
        try await session.signIn(email: "fixture@example.com", code: "123456")
        let chat = ChatModel(settings: settings); chat.draft = "keep this"
        session.rejected("new-fixture-token")
        #expect(chat.draft == "keep this"); #expect(!chat.canSend)
        try await session.signIn(email: "fixture@example.com", code: "123456")
        #expect(chat.draft == "keep this"); #expect(!chat.isThinking); #expect(chat.messages.isEmpty)
        session.rejected("new-fixture-token")
        account.withLock { $0 = UUID() }
        try await session.signIn(email: "other@example.com", code: "123456")
        #expect(chat.draft.isEmpty)
        #expect(StubURLProtocol.requests(to: host).allSatisfy { $0.url?.path() == "/auth/verify-code" })
    }
    @Test func keychainWriteFailureDoesNotEstablishSession() async throws {
        let defaults = TestDefaults(), settings = defaults.makeSettings(), storage = MemorySessionStorage()
        defer { defaults.clear() }
        let user = UUID()
        let host = StubURLProtocol.serve { _ in
            (200, Data("{\"sessionToken\":\"fixture-token\",\"user\":{\"id\":\"\(user)\",\"email\":\"fixture@example.com\"},\"expiresAt\":\"2027-01-01T00:00:00Z\"}".utf8))
        }
        settings.authURL = "http://\(host)"; storage.failsWrite = true
        let session = AuthSession(settings: settings, storage: storage, transport: transport())
        await session.restore()
        await #expect(throws: (any Error).self) { try await session.signIn(email: "fixture@example.com", code: "123456") }
        #expect(session.phase == .signedOut); #expect(session.credential == nil)
    }
    @Test func isolatedKeychainRoundTrip() throws {
        let storage = KeychainSessionStorage(service: "Evi.Tests.\(UUID().uuidString)")
        defer { try? storage.delete() }
        #expect(try storage.read() == nil)
        let saved = SessionCredential(token: "fixture-only-token", userID: UUID(), email: "fixture@example.com",
            authURL: URL(string: "http://localhost:8081")!, serverURL: URL(string: "http://localhost:8080")!)
        try storage.write(saved)
        #expect(try storage.read() == saved)
        try storage.write(saved)
        #expect(try storage.read() == saved)
        try storage.delete()
        #expect(try storage.read() == nil)
    }

}
