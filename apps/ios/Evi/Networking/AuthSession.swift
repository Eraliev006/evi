import Foundation
import Observation
import Security

struct SessionCredential: Codable, Equatable {
    let token: String
    let userID: UUID
    let email: String
    let authURL: URL
    let serverURL: URL
}

protocol SessionStorage {
    func read() throws -> SessionCredential?
    func write(_ credential: SessionCredential) throws
    func delete() throws
}

struct KeychainSessionStorage: SessionStorage {
    var service = "Evi.Auth.session"
    struct Items {
        var read: (CFDictionary) -> (OSStatus, Data?) = { query in
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query, &result)
            return (status, result as? Data)
        }
        var update: (CFDictionary, CFDictionary) -> OSStatus = SecItemUpdate
        var add: (CFDictionary) -> OSStatus = { SecItemAdd($0, nil) }
        var delete: (CFDictionary) -> OSStatus = SecItemDelete
    }
    var items = Items()

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "current", kSecAttrSynchronizable as String: false]
    }
    struct StorageError: Error, Equatable {
        enum Operation { case read, update, add, delete }
        let operation: Operation
        let status: OSStatus

        var recoveryMessage: String {
            switch status {
            case errSecInteractionNotAllowed:
                "Keychain access is restricted. Unlock your device and try again."
            case errSecNotAvailable:
                "Keychain is unavailable. Try again when it's accessible."
            default:
                "Keychain \(operation) failed (\(status)). Try again."
            }
        }
    }

    func read() throws -> SessionCredential? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, data) = items.read(query as CFDictionary)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw StorageError(operation: .read, status: status) }
        guard let data else { throw StorageError(operation: .read, status: errSecDecode) }
        return try JSONDecoder().decode(SessionCredential.self, from: data)
    }
    func write(_ credential: SessionCredential) throws {
        let data = try JSONEncoder().encode(credential)
        let values: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = items.update(query as CFDictionary, values as CFDictionary)
        switch status {
        case errSecSuccess: return
        case errSecItemNotFound:
            let added = items.add(query.merging(values) { _, value in value } as CFDictionary)
            guard added == errSecSuccess else { throw StorageError(operation: .add, status: added) }
        default:
            throw StorageError(operation: .update, status: status)
        }
    }
    func delete() throws {
        let status = items.delete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw StorageError(operation: .delete, status: status)
        }
    }
}

@Observable final class AuthSession {
    enum Phase: Equatable { case restoring, signedOut, signedIn, unavailable }
    private(set) var phase: Phase = .restoring
    private(set) var credential: SessionCredential?
    private(set) var notice: String?
    private(set) var revision = UUID()
    private(set) var isLoggingOut = false
    @ObservationIgnored private let storage: any SessionStorage
    @ObservationIgnored private let transport: URLSession
    @ObservationIgnored private weak var settings: AppSettings?
    @ObservationIgnored private var previousUser: UUID?
    @ObservationIgnored private var operation = UUID()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var models: [WeakChat] = []
    @ObservationIgnored var onInvalidate: ((Bool) -> Void)?
    private struct WeakChat { weak var value: ChatModel? }

    init(settings: AppSettings, storage: any SessionStorage = KeychainSessionStorage(), transport: URLSession = .shared) {
        self.settings = settings; self.storage = storage; self.transport = transport
    }
    func register(_ model: ChatModel) {
        models.removeAll { $0.value == nil }; models.append(WeakChat(value: model))
    }
    private func endpoints() throws -> (auth: URL, server: URL) {
        guard let settings, let auth = AppSettings.endpoint(settings.authURL),
              let server = AppSettings.endpoint(settings.serverURL) else { throw AuthClient.AuthError.invalidResponse }
        return (auth, server)
    }
    func client() throws -> AuthClient { AuthClient(baseURL: try endpoints().auth, session: transport) }
    func restore() async {
        guard !started else { return }
        started = true
        let id = operation
        do {
            let stored = try storage.read()
            notice = nil
            guard let saved = stored else { phase = .signedOut; return }
            let urls = try endpoints()
            guard saved.authURL == urls.auth, saved.serverURL == urls.server else {
                try storage.delete(); phase = .signedOut; return
            }
            credential = saved; previousUser = saved.userID
            await validate(id: id)
        } catch {
            guard id == operation else { return }
            phase = .unavailable
            notice = (error as? KeychainSessionStorage.StorageError)?.recoveryMessage
                ?? "Can't open your saved session. Try again."
        }
    }
    func retryRestore() async {
        if credential == nil { started = false; await restore() }
        else { phase = .restoring; await validate(id: operation) }
    }
    private func validate(id: UUID) async {
        guard let saved = credential else { return }
        do {
            let response = try await client().currentSession(token: saved.token)
            guard id == operation else { return }
            guard response.userId == saved.userID else { expire(); return }
            phase = .signedIn; notice = nil
        } catch AuthClient.AuthError.badStatus(401) {
            if id == operation { expire() }
        } catch {
            if id == operation { phase = .unavailable; notice = "Can't reach Auth. Your session is saved." }
        }
    }
    func signIn(email: String, code: String) async throws {
        guard !isLoggingOut else { throw CancellationError() }
        let urls = try endpoints(), id = operation
        let response = try await client().verifyCode(email: email, code: code)
        guard id == operation else { throw CancellationError() }
        let saved = SessionCredential(token: response.sessionToken, userID: response.user.id,
            email: response.user.email, authURL: urls.auth, serverURL: urls.server)
        try storage.write(saved)
        if previousUser != saved.userID { invalidateModels(keepingDraft: false) }
        credential = saved; previousUser = saved.userID; phase = .signedIn; notice = nil
        revision = UUID()
    }
    func grant(for server: URL) throws -> SessionCredential {
        let urls = try endpoints()
        guard phase == .signedIn, !isLoggingOut, let saved = credential,
              saved.authURL == urls.auth, saved.serverURL == urls.server, server == saved.serverURL else {
            throw ChatClient.ChatError.unauthorized
        }
        return saved
    }
    func rejected(_ token: String) {
        guard credential?.token == token else { return }
        expire()
    }
    private func expire() {
        previousUser = credential?.userID ?? previousUser
        credential = nil; operation = UUID(); phase = .signedOut
        notice = "Your session ended. Sign in to continue. Your draft is saved on this device."
        invalidateModels(keepingDraft: true)
        do { try storage.delete() } catch { notice = "Your session ended. Couldn't remove the saved login; try signing out again." }
    }
    private func invalidateModels(keepingDraft: Bool) {
        models.forEach { $0.value?.resetAccount(keepingDraft: keepingDraft) }
        onInvalidate?(keepingDraft); revision = UUID()
    }
    func connectionChanged() {
        operation = UUID(); credential = nil; previousUser = nil; started = true
        phase = .signedOut; notice = "Connection changed. Sign in for this server."
        invalidateModels(keepingDraft: false)
        do { try storage.delete() } catch { notice = "Couldn't remove the saved login. Try signing out again." }
    }
    func logout() async {
        guard !isLoggingOut else { return }
        isLoggingOut = true
        let saved = credential, id = UUID(); operation = id
        credential = nil; previousUser = nil; phase = .signedOut; notice = nil
        invalidateModels(keepingDraft: false)
        do { try storage.delete() } catch { notice = "Couldn't remove the saved login. Try signing out again." }
        if let saved {
            do { try await AuthClient(baseURL: saved.authURL, session: transport).logout(token: saved.token) }
            catch AuthClient.AuthError.badStatus(401) { }
            catch { if operation == id { notice = "Signed out on this device. Auth couldn't confirm revocation; the server session may still be active." } }
        }
        isLoggingOut = false
    }
}
