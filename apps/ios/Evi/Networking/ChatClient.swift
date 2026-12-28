import Foundation

struct ChatClient {
    let baseURL: URL
    var credential: SessionCredential? = nil
    var authSession: AuthSession? = nil
    var session: URLSession = .shared

    enum ChatError: LocalizedError, Equatable {
        case unauthorized
        case serverUnavailable
        case timedOut
        case unknownModel(String)
        case serverBusy(String?)
        case cancelledSend
        case conflict
        case generationFailed(String?)
        case chatNotFound
        case badStatus(Int)

        var errorDescription: String? {
            switch self {
            case .unauthorized: "Sign in to continue"
            case .serverUnavailable: "Can't reach the server"
            case .timedOut: "Evi took too long to answer"
            case .unknownModel(let model): "The server doesn't have \(model)"
            case .serverBusy: "The server can't answer right now"
            case .cancelledSend: "Stopped waiting for a reply"
            case .conflict: "The server reported a send conflict"
            case .generationFailed: "Generation failed"
            case .chatNotFound: "The server doesn't know this chat"
            case .badStatus(let code): "The server returned error \(code)"
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .unauthorized: "Your draft is saved. Sign in, then send it when you are ready."
            case .serverUnavailable: "Start it with pnpm dev, make sure Ollama is running and the address in Settings is right."
            case .timedOut: "The model may still be loading. Try again in a moment."
            case .unknownModel: "Pick another model under the message field."
            case .serverBusy(let reason): reason ?? "Make sure Ollama is running, then try again."
            case .cancelledSend: "The server may still be generating a reply. Try again to resume the same send."
            case .conflict: "The send may still be processing. You can try the same send again later."
            case .generationFailed(let reason):
                "\(reason ?? "The server saved this failure.") Starting a new generation may add another copy of your message on the server."
            case .chatNotFound: "Start a new chat to continue."
            case .badStatus: "Something broke on the server side. Its terminal log will say what."
            }
        }
    }

    // The error body Nest sends: Zod issues from validation, or just a message from the services.
    private struct ServerError: Decodable {
        struct Issue: Decodable {
            let path: [PathSegment]?
        }

        // Zod paths mix keys and array indices, e.g. ["messages", 0, "content"].
        struct PathSegment: Decodable, Equatable {
            let key: String

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let name = try? container.decode(String.self) {
                    key = name
                } else {
                    key = String(try container.decode(Int.self))
                }
            }
        }

        let code: String?
        let message: String?
        let errors: [Issue]?

        func isAbout(_ field: String) -> Bool {
            errors?.contains { $0.path?.map(\.key) == [field] } ?? false
        }
    }

    private static let unreachableCodes: Set<URLError.Code> = [
        .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet,
    ]

    private struct CreateChatRequest: Encodable {
        // Left out of the JSON when nil, so the server names the chat itself.
        let title: String?
    }

    private struct CreatedChat: Decodable {
        let id: String
    }

    struct SendRequest: Encodable {
        let key = UUID()

        private enum CodingKeys: String, CodingKey {
            case messages, model
        }
        let messages: [Message]
        // Left out of the JSON when nil, so the server picks its default.
        let model: String?
    }

    // POST /c. Returns the chat's id on the server; the caller keeps it and never creates a second chat for the same conversation.
    func createChat(title: String? = nil) async throws -> String {
        var request = URLRequest(url: baseURL.appending(path: "c"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15
        request.httpBody = try JSONEncoder().encode(CreateChatRequest(title: title))

        let data = try await load(request, model: nil)
        return try JSONDecoder().decode(CreatedChat.self, from: data).id
    }

    // POST /c/:chatId/messages. The server answers with the last message of the agent run.
    func send(_ send: SendRequest, chatID: String) async throws -> Message {
        var request = URLRequest(url: baseURL.appending(path: "c").appending(path: chatID).appending(path: "messages"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // A local model on a laptop can think for a minute, the default 60 s isn't always enough.
        request.timeoutInterval = 180
        request.setValue(send.key.uuidString, forHTTPHeaderField: "Idempotency-Key")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        request.httpBody = try encoder.encode(send)

        do {
            let data = try await load(request, model: send.model)
            return try JSONDecoder().decode(Message.self, from: data)
        } catch ChatError.badStatus(404) {
            // A 404 on this route means the server has no such chat. Never answer it by creating one silently.
            throw ChatError.chatNotFound
        }
    }

    struct SavedChat: Decodable {
        let id: UUID
        let title: String
    }
    private struct ChatList: Decodable { let chats: [SavedChat] }
    struct SavedMessage: Decodable {
        let id: UUID
        let role: Message.Role
        let content: String
    }
    private struct History: Decodable { let messages: [SavedMessage] }

    func chats() async throws -> [SavedChat] {
        var request = URLRequest(url: baseURL.appending(path: "c"))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try JSONDecoder().decode(ChatList.self, from: await load(request, model: nil)).chats
    }

    func history(chatID: String) async throws -> [SavedMessage] {
        var request = URLRequest(url: baseURL.appending(path: "c").appending(path: chatID).appending(path: "messages"))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try JSONDecoder().decode(History.self, from: await load(request, model: nil)).messages
    }

    func models() async throws -> ModelList {
        var request = URLRequest(url: baseURL.appending(path: "models"))
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data = try await load(request, model: nil)
        return try JSONDecoder().decode(ModelList.self, from: data)
    }

    private func load(_ original: URLRequest, model: String?) async throws -> Data {
        var request = original
        request.httpShouldHandleCookies = false
        if let credential {
            guard credential.serverURL == baseURL else { throw ChatError.unauthorized }
            if let authSession {
                guard try authSession.grant(for: baseURL).token == credential.token else { throw ChatError.unauthorized }
            }
            request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: RejectAuthRedirects())
        } catch let error as URLError where Self.unreachableCodes.contains(error.code) {
            throw ChatError.serverUnavailable
        } catch let error as URLError where error.code == .timedOut {
            throw ChatError.timedOut
        }

        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return data }
        if http.statusCode == 401 {
            if let credential { authSession?.rejected(credential.token) }
            throw ChatError.unauthorized
        }
        let body = try? JSONDecoder().decode(ServerError.self, from: data)
        switch body?.code {
        case "generation_failed", "model_unavailable", "unknown_model":
            throw ChatError.generationFailed(body?.message)
        default:
            break
        }
        switch http.statusCode {
        case 409:
            throw ChatError.conflict
        case 400 where body?.isAbout("model") == true:
            throw ChatError.unknownModel(model ?? "this model")
        case 503:
            throw ChatError.serverBusy(body?.message)
        default:
            throw ChatError.badStatus(http.statusCode)
        }
    }

    // Any HTTP answer, even a 404, means something is listening at this address.
    func ping() async -> Bool {
        var request = URLRequest(url: baseURL)
        request.timeoutInterval = 3
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return (try? await session.data(for: request, delegate: RejectAuthRedirects())) != nil
    }
}
