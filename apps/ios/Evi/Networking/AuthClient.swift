import Foundation

/// Only the request-code endpoint is public today; requesting a code does not sign in.
struct AuthClient {
    let baseURL: URL
    var session: URLSession = .shared

    struct CodeResponse: Decodable, Equatable {
        let message: String
        let retryAfter: Int
    }

    enum AuthError: Error, Equatable {
        case invalidEmail
        case cooldown(seconds: Int)
        case deliveryUnavailable
        case badStatus(Int)
        case invalidResponse
    }

    private struct CodeRequest: Encodable {
        let email: String
    }

    private struct Failure: Decodable {
        let retryAfter: Int?
    }

    func requestCode(email: String) async throws -> CodeResponse {
        var request = URLRequest(url: baseURL.appending(path: "auth/request-code"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(CodeRequest(email: email))
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw AuthError.invalidResponse
        }
        switch response.statusCode {
        case 202:
            let result = try JSONDecoder().decode(CodeResponse.self, from: data)
            guard result.retryAfter >= 0 else { throw AuthError.invalidResponse }
            return result
        case 400:
            throw AuthError.invalidEmail
        case 429:
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            guard let seconds = failure?.retryAfter, seconds >= 0 else {
                throw AuthError.invalidResponse
            }
            throw AuthError.cooldown(seconds: seconds)
        case 503:
            throw AuthError.deliveryUnavailable
        default:
            throw AuthError.badStatus(response.statusCode)
        }
    }
}
