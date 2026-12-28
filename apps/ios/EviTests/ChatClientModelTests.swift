import Foundation
import Testing
@testable import Evi

@Suite struct ChatClientModelTests {
    private let hello = [Message(role: .user, content: "hi")]
    private let chatID = "3f2b7c1e-8a4d-4b6e-9c1a-2d5e7f9a0b11"
    private let reply = Data(#"{"role":"assistant","content":"ok"}"#.utf8)

    private func client(_ status: Int, _ body: String) throws -> (ChatClient, host: String) {
        let data = Data(body.utf8)
        let host = StubURLProtocol.serve { _ in (status, data) }
        return (ChatClient(baseURL: try #require(URL(string: "http://\(host)"))), host)
    }

    // URLSession hands the body to URLProtocol as a stream, not as httpBody.
    private func sentJSON(to host: String) throws -> [String: Any] {
        let request = try #require(StubURLProtocol.requests(to: host).first)
        let data: Data
        if let body = request.httpBody {
            data = body
        } else {
            let stream = try #require(request.httpBodyStream)
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 64 * 1024)
            data = Data(bytes[0..<max(stream.read(&bytes, maxLength: bytes.count), 0)])
        }
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func decodesModelList() async throws {
        let (client, host) = try client(200, """
        {"models":[{"id":"qwen3:8b","name":"qwen3:8b","capabilities":["tools","vision"],"contextLength":40960}],
         "defaultModel":"qwen3:8b"}
        """)

        let list = try await client.models()

        #expect(list.defaultModel == "qwen3:8b")
        #expect(list.models.map(\.id) == ["qwen3:8b"])
        #expect(list.models.first?.capabilities == ["tools", "vision"])
        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.url?.path() == "/models")
        #expect(request.httpMethod == "GET")
    }

    @Test func decodesModelWithoutContextLength() async throws {
        let (client, _) = try client(200, """
        {"models":[{"id":"local","name":"local","capabilities":[],"contextLength":null}],"defaultModel":"local"}
        """)
        let list = try await client.models()
        let model = try #require(list.models.first)
        #expect(model.contextLength == nil)
    }

    @Test func sendsChosenModel() async throws {
        let host = StubURLProtocol.serve { [reply] _ in (200, reply) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        _ = try await client.send(.init(messages: hello, model: "qwen3:0.6b"), chatID: chatID)

        #expect(try sentJSON(to: host)["model"] as? String == "qwen3:0.6b")
    }

    @Test func leavesModelOutForServerDefault() async throws {
        let host = StubURLProtocol.serve { [reply] _ in (200, reply) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        _ = try await client.send(.init(messages: hello, model: nil), chatID: chatID)

        let body = try sentJSON(to: host)
        #expect(body["model"] == nil)
        #expect(body["messages"] != nil)
    }

    @Test func unknownModelNamesTheModel() async throws {
        let (client, _) = try client(400, """
        {"statusCode":400,"message":"Validation failed","errors":[{"path":["model"],"message":"Модели nope нет на сервере"}]}
        """)

        await #expect(throws: ChatClient.ChatError.unknownModel("nope")) {
            try await client.send(.init(messages: hello, model: "nope"), chatID: chatID)
        }
    }

    @Test func otherValidationErrorsStayGeneric() async throws {
        let (client, _) = try client(400, """
        {"statusCode":400,"message":"Validation failed","errors":[{"path":["messages",0,"content"],"message":"Required"}]}
        """)

        await #expect(throws: ChatClient.ChatError.badStatus(400)) {
            try await client.send(.init(messages: hello, model: "qwen3:8b"), chatID: chatID)
        }
    }

    @Test func serverBusyCarriesTheServerReason() async throws {
        let (client, _) = try client(503, """
        {"message":"Модель по умолчанию qwen3:8b не установлена","error":"Service Unavailable","statusCode":503}
        """)

        await #expect(throws: ChatClient.ChatError.serverBusy("Модель по умолчанию qwen3:8b не установлена")) {
            try await client.send(.init(messages: hello, model: nil), chatID: chatID)
        }
    }

    @Test func sendsToTheChatsMessagesRoute() async throws {
        let host = StubURLProtocol.serve { [reply] _ in (200, reply) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        _ = try await client.send(.init(messages: hello, model: nil), chatID: chatID)

        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.url?.path() == "/c/\(chatID)/messages")
        #expect(request.httpMethod == "POST")
        // The chat id lives in the path only, the server's schema has no such field in the body.
        #expect(try sentJSON(to: host)["chatId"] == nil)
    }

    @Test func createsAChatWithATitle() async throws {
        let host = StubURLProtocol.serve { _ in (201, Data(#"{"id":"abc"}"#.utf8)) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        let id = try await client.createChat(title: "Git help")

        #expect(id == "abc")
        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.url?.path() == "/c")
        #expect(request.httpMethod == "POST")
        #expect(try sentJSON(to: host)["title"] as? String == "Git help")
    }

    @Test func createsAChatWithoutATitleLeavesItOut() async throws {
        let host = StubURLProtocol.serve { _ in (201, Data(#"{"id":"abc"}"#.utf8)) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        _ = try await client.createChat()

        #expect(try sentJSON(to: host)["title"] == nil)
    }

    @Test func missingChatIsReportedNotRecreated() async throws {
        let (client, host) = try client(404, #"{"statusCode":404,"message":"Not Found"}"#)

        await #expect(throws: ChatClient.ChatError.chatNotFound) {
            try await client.send(.init(messages: hello, model: nil), chatID: chatID)
        }
        #expect(StubURLProtocol.requests(to: host).count == 1)
    }

    @Test func serverBusyWithoutBodyStillHasAHint() {
        let error = ChatClient.ChatError.serverBusy(nil)
        #expect(error.recoverySuggestion?.isEmpty == false)
    }
}

@Suite struct ModelCatalogTests {
    private let list = ModelList(
        models: [
            ServerModel(id: "qwen3:8b", name: "Qwen3 8B", capabilities: ["tools"], contextLength: 40960),
            ServerModel(id: "qwen3:0.6b", name: "Qwen3 0.6B", capabilities: [], contextLength: 40960),
        ],
        defaultModel: "qwen3:8b"
    )

    @Test func titlesUseServerNames() {
        let catalog = ModelCatalog(settings: AppSettings(defaults: TestDefaults().defaults))
        catalog.apply(list)

        #expect(catalog.title(for: "qwen3:0.6b") == "Qwen3 0.6B")
        #expect(catalog.title(for: nil) == "Qwen3 8B")
        #expect(catalog.defaultTitle == "Server default · Qwen3 8B")
    }

    @Test func unknownIdFallsBackToItself() {
        let catalog = ModelCatalog(settings: AppSettings(defaults: TestDefaults().defaults))
        catalog.apply(list)

        #expect(catalog.title(for: "llama3:8b") == "llama3:8b")
        #expect(catalog.isMissing("llama3:8b"))
        #expect(!catalog.isMissing("qwen3:8b"))
    }

    @Test func nothingIsMissingBeforeTheListLoads() {
        let catalog = ModelCatalog(settings: AppSettings(defaults: TestDefaults().defaults))

        #expect(!catalog.isMissing("qwen3:8b"))
        #expect(catalog.title(for: nil) == "Default model")
    }

    @Test func refreshLoadsFromTheServer() async throws {
        let host = StubURLProtocol.serve { _ in
            (200, Data(#"{"models":[{"id":"a","name":"A","capabilities":[],"contextLength":1}],"defaultModel":"a"}"#.utf8))
        }
        let store = TestDefaults()
        defer { store.clear() }
        let settings = store.makeSettings()
        settings.serverURL = "http://\(host)"
        let catalog = ModelCatalog(settings: settings)

        catalog.refresh()
        #expect(catalog.state == .loading)
        for _ in 0..<200 where catalog.state != .loaded { try await Task.sleep(for: .milliseconds(10)) }

        #expect(catalog.state == .loaded)
        #expect(catalog.models.map(\.id) == ["a"])
        #expect(catalog.serverDefault == "a")
    }

    @Test func refreshFailureIsReported() async throws {
        let store = TestDefaults()
        defer { store.clear() }
        let settings = store.makeSettings()
        settings.serverURL = "http://127.0.0.1:1"
        let catalog = ModelCatalog(settings: settings)

        catalog.refresh()
        for _ in 0..<300 where catalog.state != .failed { try await Task.sleep(for: .milliseconds(10)) }

        #expect(catalog.state == .failed)
    }
}
