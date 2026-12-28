import Foundation

/// Native email-code authentication. Tokens never follow redirects.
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
        guard AuthFormValidation.emailError(email) == nil else { throw AuthError.invalidEmail }
        var request = URLRequest(url: baseURL.appending(path: "auth/request-code"))
        request.httpShouldHandleCookies = false
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(CodeRequest(email: email))
        let (data, response) = try await session.data(for: request, delegate: RejectAuthRedirects())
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

extension AuthClient {
    struct LoginResponse: Decodable {
        struct User: Decodable { let id: UUID; let email: String }
        let sessionToken: String
        let user: User
        let expiresAt: String
    }

    struct SessionResponse: Decodable {
        let userId: UUID
        let sessionId: UUID
    }

    func verifyCode(email: String, code: String) async throws -> LoginResponse {
        let data = try await authenticatedRequest(path: "auth/verify-code", method: "POST",
            body: JSONEncoder().encode(["email": email, "code": code]), expectedStatus: 200)
        let login = try JSONDecoder().decode(LoginResponse.self, from: data)
        guard !login.sessionToken.isEmpty, login.sessionToken.utf8.allSatisfy({ (33...126).contains($0) }) else { throw AuthError.invalidResponse }
        return login
    }

    func currentSession(token: String) async throws -> SessionResponse {
        let data = try await authenticatedRequest(path: "auth/session", method: "GET", token: token, expectedStatus: 200)
        return try JSONDecoder().decode(SessionResponse.self, from: data)
    }

    func logout(token: String) async throws {
        _ = try await authenticatedRequest(path: "auth/logout", method: "POST", token: token, expectedStatus: 204)
    }

    private func authenticatedRequest(path: String, method: String, token: String? = nil, body: Data? = nil, expectedStatus: Int) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpShouldHandleCookies = false
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request, delegate: RejectAuthRedirects())
        guard let http = response as? HTTPURLResponse else { throw AuthError.invalidResponse }
        guard http.statusCode == expectedStatus else { throw AuthError.badStatus(http.statusCode) }
        return data
    }
}

final class RejectAuthRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                               newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
