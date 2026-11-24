import Foundation

struct ChatClient {
    let baseURL: URL

    enum ChatError: LocalizedError {
        case serverUnavailable
        case timedOut
        case badStatus(Int)

        var errorDescription: String? {
            switch self {
            case .serverUnavailable: "Can't reach the server"
            case .timedOut: "Evi took too long to answer"
            case .badStatus(let code): "The server returned error \(code)"
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .serverUnavailable: "Start it with pnpm dev, make sure Ollama is running and the address in Settings is right."
            case .timedOut: "The model may still be loading. Try again in a moment."
            case .badStatus: "Something broke on the server side. Its terminal log will say what."
            }
        }
    }

    private static let unreachableCodes: Set<URLError.Code> = [
        .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet,
    ]

    private struct ChatRequest: Encodable {
        let messages: [Message]
    }

    func send(_ messages: [Message]) async throws -> Message {
        var request = URLRequest(url: baseURL.appending(path: "chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // A local model on a laptop can think for a minute, the default 60 s isn't always enough.
        request.timeoutInterval = 180
        request.httpBody = try JSONEncoder().encode(ChatRequest(messages: messages))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where Self.unreachableCodes.contains(error.code) {
            throw ChatError.serverUnavailable
        } catch let error as URLError where error.code == .timedOut {
            throw ChatError.timedOut
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ChatError.badStatus(http.statusCode)
        }
        return try JSONDecoder().decode(Message.self, from: data)
    }

    // Any HTTP answer, even a 404, means something is listening at this address.
    func ping() async -> Bool {
        var request = URLRequest(url: baseURL)
        request.timeoutInterval = 3
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return (try? await URLSession.shared.data(for: request)) != nil
    }
}
