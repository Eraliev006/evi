import Foundation
import Observation

// The models the server can run. A chat's model is `nil` when it leaves the choice to the server.
@Observable
final class ModelCatalog {
    enum State: Equatable {
        case idle, loading, loaded, failed
    }

    private(set) var models: [ServerModel] = []
    private(set) var serverDefault: String?
    private(set) var state = State.idle
    private(set) var errorMessage: String?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func refresh() {
        loading?.cancel()
        errorMessage = nil
        if models.isEmpty { state = .loading }
        let client = ChatClient(baseURL: settings.serverBaseURL)
        loading = Task {
            do {
                let list = try await client.models()
                try Task.checkCancellation()
                apply(list)
            } catch {
                if !Task.isCancelled {
                    state = .failed
                    let host = client.baseURL.host() ?? "Server"
                    errorMessage = "Can't load models from \(host):\(client.baseURL.port ?? (client.baseURL.scheme == "https" ? 443 : 80)). Check Server address in Settings, then tap to retry."
                }
            }
        }
    }

    func apply(_ list: ModelList) {
        errorMessage = nil
        models = list.models
        serverDefault = list.defaultModel
        state = .loaded
    }

    func name(of id: String) -> String {
        models.first { $0.id == id }?.name ?? id
    }

    func title(for choice: String?) -> String {
        if let choice { return name(of: choice) }
        return serverDefault.map(name(of:)) ?? "Default model"
    }

    var defaultTitle: String {
        serverDefault.map { "Server default · \(name(of: $0))" } ?? "Server default"
    }

    // Only a loaded list can say a model is gone; while loading or offline every choice gets the benefit of the doubt.
    func isMissing(_ id: String) -> Bool {
        state == .loaded && !models.contains { $0.id == id }
    }
}
