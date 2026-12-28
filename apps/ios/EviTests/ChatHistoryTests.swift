import Foundation
import Testing
@testable import Evi

@Suite struct ChatHistoryTests {
    private func transport() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    @Test func listAndHistoryUseGetAndBearer() async throws {
        let chatID = UUID(), messageID = UUID()
        let host = StubURLProtocol.serve { request in
            if request.url?.path() == "/c" {
                return (200, Data("{\"chats\":[{\"id\":\"\(chatID)\",\"title\":\"Saved\"}]}".utf8))
            }
            return (200, Data("{\"messages\":[{\"id\":\"\(messageID)\",\"role\":\"user\",\"content\":\"Hello\"}]}".utf8))
        }
        let url = try #require(URL(string: "https://\(host)"))
        let credential = SessionCredential(token: "fixture-token", userID: UUID(), email: "fixture@example.com", authURL: url, serverURL: url)
        let client = ChatClient(baseURL: url, credential: credential, session: transport())
        let chats = try await client.chats()
        let history = try await client.history(chatID: chatID.uuidString)
        #expect(chats.first?.id == chatID)
        #expect(history.first?.id == messageID)
        let requests = StubURLProtocol.requests(to: host)
        #expect(requests.count == 2)
        #expect(requests.allSatisfy { $0.httpMethod == "GET" && $0.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token" })
        #expect(requests.last?.url?.path() == "/c/\(chatID)/messages")
    }

    @Test func savedChatLoadsOnceAndKeepsMessageIdentity() async throws {
        let messageID = UUID()
        let host = StubURLProtocol.serve { _ in
            (200, Data("{\"messages\":[{\"id\":\"\(messageID)\",\"role\":\"user\",\"content\":\"Earlier\"}]}".utf8))
        }
        let defaults = TestDefaults(); defer { defaults.clear() }
        let settings = defaults.makeSettings()
        let url = try #require(URL(string: "https://\(host)"))
        let chat = ChatModel(settings: settings, saved: .init(id: UUID(), title: "Saved title"), serverURL: url)
        chat.draft = "Next"
        #expect(!chat.canSend)
        #expect(!chat.isEmpty)
        #expect(chat.title == "Saved title")
        await chat.loadHistory(transport: transport())
        await chat.loadHistory(transport: transport())
        #expect(chat.messages.first?.id == messageID)
        #expect(chat.draft == "Next")
        #expect(chat.canSend)
        #expect(StubURLProtocol.requests(to: host).count == 1)
    }

    @Test func failedHistoryDoesNotAllowSendingPartialContext() async throws {
        let host = StubURLProtocol.serve { _ in (503, Data("{}".utf8)) }
        let defaults = TestDefaults(); defer { defaults.clear() }
        let chat = ChatModel(settings: defaults.makeSettings(), saved: .init(id: UUID(), title: "Saved"), serverURL: try #require(URL(string: "https://\(host)")))
        chat.draft = "Next"
        await chat.loadHistory(transport: transport())
        #expect(chat.needsHistory)
        #expect(chat.historyError != nil)
        #expect(!chat.canSend)
        #expect(chat.messages.isEmpty)
    }
    @Test func refreshMergesWithoutDuplicatesAndLogoutClearsServerChats() async throws {
        let id = UUID(), user = UUID()
        let host = StubURLProtocol.serve { request in
            if request.url?.path() == "/auth/session" {
                return (200, Data("{\"userId\":\"\(user)\",\"sessionId\":\"\(UUID())\"}".utf8))
            }
            if request.url?.path() == "/auth/logout" { return (204, Data()) }
            return (200, Data("{\"chats\":[{\"id\":\"\(id)\",\"title\":\"Saved\"}]}".utf8))
        }
        let defaults = TestDefaults(); defer { defaults.clear() }
        let settings = defaults.makeSettings()
        settings.serverURL = "https://\(host)"; settings.authURL = settings.serverURL
        let store = ChatStore(settings: settings, authentication: true)
        let url = try #require(URL(string: settings.serverURL))
        let session = try #require(settings.authSession)
        // Install a restored session using the same store callback, as on app launch.
        let restored = AuthSession(settings: settings, storage: MemorySessionStorage(.init(token: "fixture-token", userID: user, email: "fixture@example.com", authURL: url, serverURL: url)), transport: transport())
        restored.onInvalidate = session.onInvalidate
        settings.authSession = restored
        await restored.restore()
        store.chats.first?.draft = "Local draft"
        await store.refreshChats(transport: transport())
        let saved = try #require(store.chats.first { $0.serverChatId != nil })
        store.selection = saved.id
        await store.refreshChats(transport: transport())
        #expect(store.chats.filter { $0.serverChatId != nil }.count == 1)
        #expect(store.chat(id: saved.id) === saved)
        #expect(store.selectedChat === saved)
        store.newChat()
        #expect(store.selectedChat?.draft == "Local draft")
        store.selection = saved.id
        await restored.logout()
        #expect(store.chats.count == 1)
        #expect(store.chats.first?.serverChatId == nil)
        #expect(store.selectedChat === store.chats.first)
    }

    @Test func quickChatBecomesTheSelectedConversation() {
        let defaults = TestDefaults()
        defer { defaults.clear() }
        let settings = defaults.makeSettings()
        let store = ChatStore(settings: settings)
        #expect(store.selectedChat === store.chats.first)
        let quickChat = ChatModel(settings: settings)
        store.adopt(quickChat)
        #expect(store.selectedChat === quickChat)
    }
}
