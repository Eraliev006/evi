import Foundation
import Testing
@testable import Evi

@Suite struct ChatSettingsTests {
    private let store = TestDefaults()

    private func settings(model: ModelChoice) -> AppSettings {
        let settings = store.makeSettings()
        settings.defaultModel = model
        return settings
    }

    @Test func newChatModelUsesDefaultModel() {
        defer { store.clear() }
        let chat = ChatModel(settings: settings(model: .claudeSonnet))

        #expect(chat.model == .claudeSonnet)
    }

    @Test func storeCreatesChatsWithDefaultModel() throws {
        defer { store.clear() }
        let chats = ChatStore(settings: settings(model: .claudeSonnet))

        #expect(chats.chats.map(\.model) == [.claudeSonnet])

        let only = try #require(chats.chats.first)
        chats.delete(only)
        #expect(chats.chats.map(\.model) == [.claudeSonnet])
    }

    @Test func newChatAfterChangingDefaultUsesNewModel() {
        defer { store.clear() }
        let settings = settings(model: .qwen)
        let chats = ChatStore(settings: settings)
        settings.defaultModel = .claudeSonnet

        chats.newChat()

        #expect(chats.chats.allSatisfy { $0.model == .claudeSonnet })
    }

    @Test func sendsToServerFromSettings() async throws {
        defer { store.clear() }
        let host = StubURLProtocol.serve { _ in (200, Data(#"{"role":"assistant","content":"hi"}"#.utf8)) }
        let settings = store.makeSettings()
        settings.serverURL = "http://\(host):9000"
        let chat = ChatModel(settings: settings)
        chat.draft = "Hello"
        chat.submit()
        #expect(chat.isThinking)

        try await waitUntil { !chat.isThinking }

        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.url?.absoluteString == "http://\(host):9000/chat")
        #expect(request.httpMethod == "POST")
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
