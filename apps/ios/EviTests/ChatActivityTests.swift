#if os(macOS)
import Foundation
import Testing
@testable import Evi

@Suite struct ChatActivityTests {
    private let store = TestDefaults()

    private func chat(replyingWith status: Int, body: String) -> ChatModel {
        let host = StubURLProtocol.serveChat { _ in (status, Data(body.utf8)) }
        let settings = store.makeSettings()
        settings.serverURL = "http://\(host):9000"
        return ChatModel(settings: settings)
    }

    @Test func emptyChatHasNoReply() {
        defer { store.clear() }
        let chat = ChatModel(settings: store.makeSettings())
        let activity = ChatActivity(chat)

        #expect(activity.id == chat.id)
        #expect(activity.title == "New chat")
        #expect(!activity.isThinking)
        #expect(activity.lastReplyID == nil && activity.lastReply == nil && activity.errorText == nil)
    }

    @Test func thinkingChatHasTitleButNoReplyYet() {
        defer { store.clear() }
        let chat = chat(replyingWith: 200, body: #"{"role":"assistant","content":"hi"}"#)
        chat.draft = "Explain agents"
        chat.submit()
        let activity = ChatActivity(chat)

        #expect(activity.isThinking)
        #expect(activity.title == "Explain agents")
        #expect(activity.lastReply == nil)
        chat.stop()
    }

    @Test func finishedChatCarriesLastReply() async throws {
        defer { store.clear() }
        let chat = chat(replyingWith: 200, body: #"{"role":"assistant","content":"hi"}"#)
        chat.draft = "Hello"
        chat.submit()
        try await waitUntil { !chat.isThinking }
        let activity = ChatActivity(chat)

        #expect(!activity.isThinking)
        #expect(activity.lastReply == "hi")
        #expect(activity.lastReplyID == chat.messages.last?.id)
        #expect(activity.errorText == nil)
    }

    @Test func regenerateKeepsEarlierReplyUntilTheNewOneArrives() async throws {
        defer { store.clear() }
        let chat = chat(replyingWith: 200, body: #"{"role":"assistant","content":"hi"}"#)
        chat.draft = "Hello"
        chat.submit()
        try await waitUntil { !chat.isThinking }
        let first = ChatActivity(chat)

        chat.regenerate()
        let during = ChatActivity(chat)
        try await waitUntil { !chat.isThinking }
        let after = ChatActivity(chat)

        #expect(during.isThinking)
        #expect(during.lastReplyID == nil)
        #expect(after.lastReplyID != nil && after.lastReplyID != first.lastReplyID)
    }

    @Test func failedChatCarriesError() async throws {
        defer { store.clear() }
        let chat = chat(replyingWith: 500, body: "{}")
        chat.draft = "Hello"
        chat.submit()
        try await waitUntil { !chat.isThinking }
        let activity = ChatActivity(chat)

        #expect(activity.errorText != nil)
        #expect(activity.lastReply == nil)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
#endif
