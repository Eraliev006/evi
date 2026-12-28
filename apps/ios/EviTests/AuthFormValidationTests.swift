import Foundation
import Testing
@testable import Evi

@Suite struct AuthFormValidationTests {
    @Test(arguments: ["", " ", "abc", "a@", "@example.com", "a@b", "a@@example.com", "a b@example.com", ".a@example.com", "a..b@example.com", "a@-example.com", "a@example..com", "a@example.com\ninvalid"])
    func rejectsMalformedEmail(_ email: String) {
        #expect(AuthFormValidation.emailError(email) != nil)
    }
    @Test(arguments: ["name@example.com", " first.last+tag@example.co.uk ", "A_B@sub.example.com"])
    func acceptsNormalAddresses(_ email: String) {
        #expect(AuthFormValidation.emailError(email) == nil)
    }
    @Test func invalidAddressNeverRequestsMail() async throws {
        let host = StubURLProtocol.serve { _ in (202, Data()) }
        let client = AuthClient(baseURL: URL(string: "http://\(host)")!)
        await #expect(throws: AuthClient.AuthError.invalidEmail) { try await client.requestCode(email: "a@") }
        #expect(StubURLProtocol.requests(to: host).isEmpty)
    }
    @Test func serverErrorsHaveSpecificRecovery() {
        #expect(AuthFormValidation.message(for: AuthClient.AuthError.badStatus(401), verifying: true).contains("invalid or expired"))
        #expect(AuthFormValidation.message(for: AuthClient.AuthError.badStatus(429), verifying: true).contains("Too many attempts"))
        #expect(AuthFormValidation.message(for: AuthClient.AuthError.deliveryUnavailable, verifying: false).contains("Email delivery"))
        #expect(AuthFormValidation.message(for: AuthClient.AuthError.badStatus(503), verifying: true).contains("temporarily unavailable"))
        #expect(AuthFormValidation.message(for: URLError(.timedOut), verifying: false).contains("too long"))
    }
    @Test func cooldownCountsDownAndExpiresWithoutGoingNegative() {
        let now = Date(timeIntervalSince1970: 100)
        #expect(AuthFormValidation.cooldownRemaining(until: now.addingTimeInterval(51), now: now) == 51)
        #expect(AuthFormValidation.cooldownRemaining(until: now.addingTimeInterval(0.1), now: now) == 1)
        #expect(AuthFormValidation.cooldownRemaining(until: now, now: now) == 0)
        #expect(AuthFormValidation.cooldownRemaining(until: now.addingTimeInterval(-5), now: now) == 0)
    }

}
