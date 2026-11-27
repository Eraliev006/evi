import Foundation
import Testing
@testable import Evi

@Suite struct ChatClientModelTests {
    private let hello = [Message(role: .user, content: "hi")]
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

    @Test func sendsChosenModel() async throws {
        let host = StubURLProtocol.serve { [reply] _ in (200, reply) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        _ = try await client.send(hello, model: "qwen3:0.6b")

        #expect(try sentJSON(to: host)["model"] as? String == "qwen3:0.6b")
    }

    @Test func leavesModelOutForServerDefault() async throws {
        let host = StubURLProtocol.serve { [reply] _ in (200, reply) }
        let client = ChatClient(baseURL: try #require(URL(string: "http://\(host)")))

        _ = try await client.send(hello, model: nil)

        let body = try sentJSON(to: host)
        #expect(body["model"] == nil)
        #expect(body["messages"] != nil)
    }

    @Test func unknownModelNamesTheModel() async throws {
        let (client, _) = try client(400, """
        {"statusCode":400,"message":"Validation failed","errors":[{"path":["model"],"message":"Модели nope нет на сервере"}]}
        """)

        await #expect(throws: ChatClient.ChatError.unknownModel("nope")) {
            try await client.send(hello, model: "nope")
        }
    }

    @Test func otherValidationErrorsStayGeneric() async throws {
        let (client, _) = try client(400, """
        {"statusCode":400,"message":"Validation failed","errors":[{"path":["messages",0,"content"],"message":"Required"}]}
        """)

        await #expect(throws: ChatClient.ChatError.badStatus(400)) {
            try await client.send(hello, model: "qwen3:8b")
        }
    }

    @Test func serverBusyCarriesTheServerReason() async throws {
        let (client, _) = try client(503, """
        {"message":"Модель по умолчанию qwen3:8b не установлена","error":"Service Unavailable","statusCode":503}
        """)

        await #expect(throws: ChatClient.ChatError.serverBusy("Модель по умолчанию qwen3:8b не установлена")) {
            try await client.send(hello)
        }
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
