import Foundation
import Testing
@testable import Evi

@Suite struct AuthClientTests {
    private func client(status: Int, body: String) throws -> (AuthClient, String) {
        let data = Data(body.utf8)
        let host = StubURLProtocol.serve { _ in (status, data) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AuthClient(
            baseURL: try #require(URL(string: "http://\(host)")),
            session: URLSession(configuration: configuration)
        )
        return (client, host)
    }

    @Test func requestsCodeWithoutClaimingSignIn() async throws {
        let (client, host) = try client(status: 202, body: #"{"message":"Code request accepted","retryAfter":60}"#)
        let result = try await client.requestCode(email: "user@example.com")
        #expect(result.retryAfter == 60)
        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.url?.path() == "/auth/request-code")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func preservesServerCooldown() async throws {
        let (client, _) = try client(status: 429, body: #"{"message":"Too many code requests","retryAfter":37}"#)
        await #expect(throws: AuthClient.AuthError.cooldown(seconds: 37)) {
            try await client.requestCode(email: "user@example.com")
        }
    }

    @Test func distinguishesValidationAndDeliveryFailure() async throws {
        for (status, expected) in [(400, AuthClient.AuthError.invalidEmail), (503, .deliveryUnavailable)] {
            let (client, _) = try client(status: status, body: "{}")
            await #expect(throws: expected) {
                try await client.requestCode(email: "user@example.com")
            }
        }
    }

    @Test func rejectsUnexpectedSuccessAndMalformedCooldown() async throws {
        let (unexpected, _) = try client(status: 200, body: "{}")
        await #expect(throws: AuthClient.AuthError.badStatus(200)) {
            try await unexpected.requestCode(email: "user@example.com")
        }
        let (malformed, _) = try client(status: 429, body: #"{"retryAfter":-1}"#)
        await #expect(throws: AuthClient.AuthError.invalidResponse) {
            try await malformed.requestCode(email: "user@example.com")
        }
    }
    @Test func sessionUsesBearerAndDecodesIdentity() async throws {
        let user = UUID(), session = UUID()
        let (client, host) = try client(status: 200, body: "{\"userId\":\"\(user)\",\"sessionId\":\"\(session)\"}")
        let result = try await client.currentSession(token: "test-session")
        #expect(result.userId == user)
        #expect(result.sessionId == session)
        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.url?.path() == "/auth/session")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-session")
    }

    @Test func sessionDistinguishesUnauthorizedAndUnavailable() async throws {
        for status in [401, 503] {
            let (client, _) = try client(status: status, body: "{}")
            await #expect(throws: AuthClient.AuthError.badStatus(status)) {
                try await client.currentSession(token: "test-session")
            }
        }
    }

    @Test func logoutUsesCurrentBearer() async throws {
        let (client, host) = try client(status: 204, body: "")
        try await client.logout(token: "test-session")
        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/auth/logout")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-session")
    }

}
