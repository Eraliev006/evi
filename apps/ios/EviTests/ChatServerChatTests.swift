import Foundation
import Synchronization
import Testing
@testable import Evi

// One conversation talks to one server chat. Retry, Regenerate and a failed first message must never
// leave the server with a second chat that nobody sees.
@Suite struct ChatServerChatTests {
    private let store = TestDefaults()
    private let ok = Data(#"{"role":"assistant","content":"hi"}"#.utf8)

    private func chat(host: String) -> ChatModel {
        let settings = store.makeSettings()
        settings.serverURL = "http://\(host):9000"
        return ChatModel(settings: settings)
    }

    private func creations(on host: String) -> Int {
        StubURLProtocol.requests(to: host).filter { $0.url?.path() == "/c" }.count
    }

    private func messageRequests(on host: String) -> [String] {
        StubURLProtocol.requests(to: host).compactMap { $0.url?.path() }.filter { $0 != "/c" }
    }

    private func keys(on host: String) throws -> [UUID] {
        try StubURLProtocol.requests(to: host).filter { $0.url?.path() != "/c" }.map { request in
            let header = try #require(request.value(forHTTPHeaderField: "Idempotency-Key"))
            return try #require(UUID(uuidString: header))
        }
    }

    private func finish(_ chat: ChatModel) async throws {
        for _ in 0..<300 where chat.isThinking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!chat.isThinking)
    }

    @Test func serverIdIsKeptApartFromTheLocalOne() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat(id: "server-1") { [ok] _ in (200, ok) }
        let chat = chat(host: host)
        #expect(chat.serverChatId == nil)

        chat.draft = "Hello"
        chat.submit()
        try await finish(chat)

        #expect(chat.serverChatId == "server-1")
        #expect(chat.serverChatId != chat.id.uuidString)
        #expect(messageRequests(on: host) == ["/c/server-1/messages"])
    }

    @Test func nextMessagesReuseTheChat() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat(id: "server-1") { [ok] _ in (200, ok) }
        let chat = chat(host: host)

        chat.draft = "One"
        chat.submit()
        try await finish(chat)
        chat.draft = "Two"
        chat.submit()
        try await finish(chat)

        #expect(Set(try keys(on: host)).count == 2)
        #expect(creations(on: host) == 1)
        #expect(messageRequests(on: host) == ["/c/server-1/messages", "/c/server-1/messages"])
    }

    @Test func regenerateAndEditStayInTheSameChat() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat(id: "server-1") { [ok] _ in (200, ok) }
        let chat = chat(host: host)
        chat.draft = "One"
        chat.submit()
        try await finish(chat)

        chat.regenerate()
        try await finish(chat)
        let first = try #require(chat.messages.first)
        chat.resend(first, as: "One, but better")
        try await finish(chat)

        #expect(Set(try keys(on: host)).count == 3)
        #expect(creations(on: host) == 1)
        #expect(messageRequests(on: host).count == 3)
        #expect(Set(messageRequests(on: host)) == ["/c/server-1/messages"])
    }

    @Test func failedCreationIsRetriedWithoutAChatLeftBehind() async throws {
        defer { store.clear() }
        let attempts = Mutex(0)
        let host = StubURLProtocol.serveChat(
            id: "server-1",
            create: { _ in
                let attempt = attempts.withLock { $0 += 1; return $0 }
                return attempt == 1 ? (503, Data(#"{"message":"db is down"}"#.utf8)) : (201, Data(#"{"id":"server-1"}"#.utf8))
            },
            reply: { [ok] _ in (200, ok) }
        )
        let chat = chat(host: host)

        chat.draft = "Hello"
        chat.submit()
        try await finish(chat)

        // Nothing was created, nothing was sent, and the user's message is still there to retry.
        #expect(chat.serverChatId == nil)
        #expect(chat.errorText != nil)
        #expect(chat.messages.map(\.role) == [.user])
        #expect(messageRequests(on: host).isEmpty)

        chat.retry()
        try await finish(chat)

        #expect(chat.serverChatId == "server-1")
        #expect(chat.errorText == nil)
        #expect(chat.messages.map(\.role) == [.user, .assistant])
        #expect(messageRequests(on: host) == ["/c/server-1/messages"])
    }

    @Test func savedFailureRequiresNewGenerationInTheSameChat() async throws {
        defer { store.clear() }
        let attempts = Mutex(0)
        let host = StubURLProtocol.serveChat(id: "server-1") { [ok] _ in
            attempts.withLock { $0 += 1; return $0 } == 1 ? (503, Data(#"{"code":"model_unavailable","message":"ollama is down"}"#.utf8)) : (200, ok)
        }
        let chat = chat(host: host)

        chat.draft = "Hello"
        chat.submit()
        try await finish(chat)
        #expect(chat.serverChatId == "server-1")
        #expect(chat.errorText != nil)

        #expect(chat.failure?.needsNewGeneration == true)
        chat.retry()
        #expect(messageRequests(on: host).count == 1)
        chat.regenerate()
        try await finish(chat)

        #expect(Set(try keys(on: host)).count == 2)
        #expect(chat.messages.map(\.role) == [.user, .assistant])
        #expect(creations(on: host) == 1)
        #expect(messageRequests(on: host) == ["/c/server-1/messages", "/c/server-1/messages"])
        #expect(chat.errorText == nil)
    }

    @Test func transportRetrySendsTheOriginalPayloadAndKey() async throws {
        defer { store.clear() }
        let bodies = Mutex<[Data]>([])
        let host = StubURLProtocol.serveChat(id: "server-1") { [ok] request in
            let body: Data
            if let data = request.httpBody {
                body = data
            } else if let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                var bytes = [UInt8](repeating: 0, count: 4096)
                let count = stream.read(&bytes, maxLength: bytes.count)
                body = Data(bytes.prefix(max(0, count)))
            } else {
                body = Data()
            }
            let count = bodies.withLock { $0.append(body); return $0.count }
            if count == 1 { throw URLError(.timedOut) }
            return (201, ok)
        }
        let chat = chat(host: host)
        chat.model = "original"
        chat.draft = "Hello"
        chat.submit()
        try await finish(chat)
        #expect(chat.serverChatId == "server-1")
        #expect(chat.errorText == ChatClient.ChatError.timedOut.errorDescription)

        chat.model = "changed"
        chat.draft = "Another draft"
        chat.retry()
        try await finish(chat)
        chat.retry()

        let sent = bodies.withLock { $0 }
        #expect(sent.count == 2)
        #expect(sent.first == sent.last)
        let json = try JSONSerialization.jsonObject(with: #require(sent.first)) as? [String: Any]
        #expect(json?["model"] as? String == "original")
        #expect((json?["messages"] as? [[String: String]])?.first?["content"] == "Hello")
        #expect(Set(try keys(on: host)).count == 1)
        #expect(creations(on: host) == 1)
        #expect(chat.messages.map(\.role) == [.user, .assistant])
        #expect(chat.errorText == nil)
    }

    @Test(arguments: ["processing", "payload mismatch"])
    func conflictAllowsOnlyManualRetry(reason: String) async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat { _ in
            (409, Data(reason.utf8))
        }
        let chat = chat(host: host)
        chat.draft = "Hello"
        chat.submit()
        try await finish(chat)

        #expect(chat.errorText == ChatClient.ChatError.conflict.errorDescription)
        #expect(chat.messages.map(\.role) == [.user])
        #expect(messageRequests(on: host).count == 1)
        chat.retry()
        try await finish(chat)
        #expect(messageRequests(on: host).count == 2)
        #expect(Set(try keys(on: host)).count == 1)
        #expect(chat.messages.map(\.role) == [.user])
    }

    @Test func stoppedSendCanBeRetriedWhileOldResponseIsOutstanding() async throws {
        defer { store.clear() }
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let attempts = Mutex(0)
        let host = StubURLProtocol.serveChat { _ in
            if attempts.withLock({ $0 += 1; return $0 }) == 1 {
                _ = release.wait(timeout: .now() + 5)
                return (201, Data(#"{"role":"assistant","content":"old"}"#.utf8))
            }
            return (201, Data(#"{"role":"assistant","content":"retried"}"#.utf8))
        }
        let chat = chat(host: host)
        chat.draft = "Hello"
        chat.submit()
        for _ in 0..<300 where attempts.withLock({ $0 }) == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(attempts.withLock { $0 } == 1)

        chat.stop()
        chat.retry()
        #expect(chat.isThinking)
        release.signal()
        try await finish(chat)

        #expect(chat.messages.map(\.content) == ["Hello", "retried"])
        #expect(chat.errorText == nil)
        #expect(messageRequests(on: host).count == 2)
        #expect(Set(try keys(on: host)).count == 1)
        #expect(creations(on: host) == 1)
    }

    @Test func missingChatIsShownAndNotReplaced() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat(id: "server-1") { _ in (404, Data(#"{"statusCode":404}"#.utf8)) }
        let chat = chat(host: host)

        chat.draft = "Hello"
        chat.submit()
        try await finish(chat)
        chat.regenerate()
        try await finish(chat)

        #expect(chat.errorText == ChatClient.ChatError.chatNotFound.errorDescription)
        #expect(creations(on: host) == 1)
        #expect(chat.serverChatId == "server-1")
    }

    @Test func titleComesFromTheFirstMessage() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat { [ok] _ in (200, ok) }
        let chat = chat(host: host)

        chat.draft = "Explain agents"
        chat.submit()
        try await finish(chat)

        let request = try #require(StubURLProtocol.requests(to: host).first)
        let body = try #require(request.httpBody ?? request.httpBodyStream.map { stream -> Data in
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 4096)
            return Data(bytes[0..<max(stream.read(&bytes, maxLength: bytes.count), 0)])
        })
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["title"] as? String == "Explain agents")
    }
}
