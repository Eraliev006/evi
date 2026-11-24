import Foundation
import Observation

@Observable
final class ConnectionCheck {
    enum Status { case idle, checking, connected, unreachable }

    private(set) var status = Status.idle
    @ObservationIgnored private var task: Task<Void, Never>?

    func run(_ url: URL) {
        task?.cancel()
        status = .checking
        task = Task {
            let reachable = await ChatClient(baseURL: url).ping()
            guard !Task.isCancelled else { return }
            status = reachable ? .connected : .unreachable
        }
    }

    func reset() {
        task?.cancel()
        task = nil
        status = .idle
    }
}
