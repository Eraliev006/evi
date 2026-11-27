import Foundation

struct ChatClient {
    let baseURL: URL

    enum ChatError: LocalizedError, Equatable {
        case serverUnavailable
        case timedOut
        case unknownModel(String)
        case serverBusy(String?)
        case badStatus(Int)

        var errorDescription: String? {
            switch self {
            case .serverUnavailable: "Can't reach the server"
            case .timedOut: "Evi took too long to answer"
            case .unknownModel(let model): "The server doesn't have \(model)"
            case .serverBusy: "The server can't answer right now"
            case .badStatus(let code): "The server returned error \(code)"
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .serverUnavailable: "Start it with pnpm dev, make sure Ollama is running and the address in Settings is right."
            case .timedOut: "The model may still be loading. Try again in a moment."
            case .unknownModel: "Pick another model under the message field."
            case .serverBusy(let reason): reason ?? "Make sure Ollama is running, then try again."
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

        let message: String?
        let errors: [Issue]?

        func isAbout(_ field: String) -> Bool {
            errors?.contains { $0.path?.map(\.key) == [field] } ?? false
        }
    }

    private static let unreachableCodes: Set<URLError.Code> = [
        .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet,
    ]

    private struct ChatRequest: Encodable {
        let messages: [Message]
        // Left out of the JSON when nil, so the server picks its default.
        let model: String?
    }

    func send(_ messages: [Message], model: String? = nil) async throws -> Message {
        var request = URLRequest(url: baseURL.appending(path: "chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // A local model on a laptop can think for a minute, the default 60 s isn't always enough.
        request.timeoutInterval = 180
        request.httpBody = try JSONEncoder().encode(ChatRequest(messages: messages, model: model))

        let data = try await load(request, model: model)
        return try JSONDecoder().decode(Message.self, from: data)
    }

    func models() async throws -> ModelList {
        var request = URLRequest(url: baseURL.appending(path: "models"))
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data = try await load(request, model: nil)
        return try JSONDecoder().decode(ModelList.self, from: data)
    }

    private func load(_ request: URLRequest, model: String?) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where Self.unreachableCodes.contains(error.code) {
            throw ChatError.serverUnavailable
        } catch let error as URLError where error.code == .timedOut {
            throw ChatError.timedOut
        }

        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return data }
        let body = try? JSONDecoder().decode(ServerError.self, from: data)
        switch http.statusCode {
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
        return (try? await URLSession.shared.data(for: request)) != nil
    }
}
