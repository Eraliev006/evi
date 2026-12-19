import Foundation
import Testing
@testable import Evi

@Suite struct ChatSettingsTests {
    private let store = TestDefaults()

    private func settings(model: String?) -> AppSettings {
        let settings = store.makeSettings()
        settings.defaultModel = model
        return settings
    }

    @Test func newChatModelUsesDefaultModel() {
        defer { store.clear() }
        let chat = ChatModel(settings: settings(model: "qwen3:0.6b"))

        #expect(chat.model == "qwen3:0.6b")
    }

    @Test func storeCreatesChatsWithDefaultModel() throws {
        defer { store.clear() }
        let chats = ChatStore(settings: settings(model: "qwen3:0.6b"))

        #expect(chats.chats.map(\.model) == ["qwen3:0.6b"])

        let only = try #require(chats.chats.first)
        chats.delete(only)
        #expect(chats.chats.map(\.model) == ["qwen3:0.6b"])
    }

    @Test func newChatAfterChangingDefaultUsesNewModel() {
        defer { store.clear() }
        let settings = settings(model: nil)
        let chats = ChatStore(settings: settings)
        settings.defaultModel = "qwen3:0.6b"

        chats.newChat()

        #expect(chats.chats.allSatisfy { $0.model == "qwen3:0.6b" })
    }

    @Test func sendsToServerFromSettings() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serveChat(id: "chat-1") { _ in (200, Data(#"{"role":"assistant","content":"hi"}"#.utf8)) }
        let settings = store.makeSettings()
        settings.serverURL = "http://\(host):9000"
        let chat = ChatModel(settings: settings)
        chat.draft = "Hello"
        chat.submit()
        #expect(chat.isThinking)

        try await waitUntil { !chat.isThinking }

        let requests = StubURLProtocol.requests(to: host)
        #expect(requests.map { $0.url?.absoluteString } == ["http://\(host):9000/c", "http://\(host):9000/c/chat-1/messages"])
        #expect(requests.allSatisfy { $0.httpMethod == "POST" })
        #expect(chat.serverChatId == "chat-1")
        #expect(chat.messages.last?.content == "hi")
        #expect(chat.errorText == nil)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
