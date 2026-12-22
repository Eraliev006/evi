import Foundation

enum AuthFormValidation {
    static func cooldownRemaining(until deadline: Date, now: Date) -> Int {
        max(0, Int(ceil(deadline.timeIntervalSince(now))))
    }

    static func emailError(_ input: String) -> String? {
        let email = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return "Enter your email address." }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard email.utf8.count <= 254, parts.count == 2, parts[0].utf8.count <= 64,
              email.range(of: #"^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(?:\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,}$"#, options: .regularExpression) != nil else {
            return "Enter a valid email address, like name@example.com."
        }
        return nil
    }

    static func message(for error: Error, verifying: Bool) -> String {
        switch error {
        case AuthClient.AuthError.badStatus(400): verifying ? "Enter the six-digit code from your email." : "Check your email address."
        case AuthClient.AuthError.badStatus(401): "That code is invalid or expired. Check it or request a new one."
        case AuthClient.AuthError.badStatus(429): "Too many attempts. Request a new code."
        case AuthClient.AuthError.cooldown(let seconds): "Wait \(seconds) seconds before requesting another code."
        case AuthClient.AuthError.invalidEmail: "Enter a valid email address, like name@example.com."
        case AuthClient.AuthError.deliveryUnavailable: "Email delivery is unavailable. Try again in a moment."
        case AuthClient.AuthError.badStatus(503): "Auth is temporarily unavailable. Try again in a moment."
        case AuthClient.AuthError.invalidResponse: "Auth returned an unexpected response. Check its address in Settings."
        case is KeychainSessionStorage.StorageError: "Couldn't save your login in Keychain. Unlock your device and try again."
        case let error as URLError where error.code == .timedOut: "Auth took too long to respond. Try again."
        default: "Couldn't reach Auth. Check your connection and try again."
        }
    }
}
