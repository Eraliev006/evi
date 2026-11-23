import Foundation

struct ChatClient {
    var baseURL = URL(string: "http://localhost:8080")!

    enum ChatError: LocalizedError {
        case serverUnavailable
        case badStatus(Int)

        var errorDescription: String? {
            switch self {
            case .serverUnavailable:
                "The server isn't responding. Make sure pnpm dev and Ollama are running."
            case .badStatus(let code):
                "The server returned error \(code)."
            }
        }
    }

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
        } catch let error as URLError where error.code == .cannotConnectToHost {
            throw ChatError.serverUnavailable
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ChatError.badStatus(http.statusCode)
        }
        return try JSONDecoder().decode(Message.self, from: data)
    }
}
