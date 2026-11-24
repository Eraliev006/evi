import Foundation
import Observation

enum ModelChoice: String, CaseIterable, Identifiable {
    case qwen = "qwen3:8b"
    case claudeSonnet = "Claude Sonnet"

    var id: Self { self }
    var isAvailable: Bool { self == .qwen }
}

enum PermissionMode: String, CaseIterable, Identifiable {
    case ask = "Ask first"
    case acceptEdits = "Accept edits"
    case readOnly = "Read only"

    var id: Self { self }
}

@Observable
final class ChatModel: Identifiable {
    let id = UUID()
    private(set) var messages: [Message] = []
    private(set) var isThinking = false
    private(set) var failure: ChatFailure?
    var draft = ""
    var model: ModelChoice
    var mode: PermissionMode = .ask

    private let settings: AppSettings
    private var request: Task<Void, Never>?

    init(settings: AppSettings) {
        self.settings = settings
        model = settings.defaultModel
    }

    var errorText: String? { failure?.title }

    var title: String {
        guard let first = messages.first(where: { $0.role == .user }) else { return "New chat" }
        return String(first.content.prefix(40))
    }

    var isEmpty: Bool {
        messages.isEmpty && !isThinking && failure == nil
    }

    var canSend: Bool {
        !isThinking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var lastReplyID: UUID? {
        messages.last?.role == .assistant ? messages.last?.id : nil
    }

    func contains(_ text: String) -> Bool {
        title.localizedCaseInsensitiveContains(text)
            || messages.contains { $0.content.localizedCaseInsensitiveContains(text) }
    }

    func submit() {
        guard canSend else { return }
        messages.append(Message(role: .user, content: draft.trimmingCharacters(in: .whitespacesAndNewlines)))
        draft = ""
        requestReply()
    }

    func stop() {
        request?.cancel()
        request = nil
        isThinking = false
    }

    func regenerate() {
        guard !isThinking else { return }
        while messages.last?.role == .assistant { messages.removeLast() }
        guard messages.last?.role == .user else { return }
        requestReply()
    }

    func resend(_ message: Message, as text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message.role == .user, !text.isEmpty,
              let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        stop()
        messages.removeSubrange(index...)
        messages.append(Message(role: .user, content: text))
        requestReply()
    }

    private func requestReply() {
        failure = nil
        isThinking = true
        let history = messages
        let client = ChatClient(baseURL: settings.serverBaseURL)
        request = Task {
            do {
                let reply = try await client.send(history)
                try Task.checkCancellation()
                messages.append(reply)
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                failure = ChatFailure(error)
            }
            // A cancelled request must not reset the state of the one that replaced it.
            if !Task.isCancelled { isThinking = false }
        }
    }
}

#if DEBUG
extension ChatModel {
    static func demo(settings: AppSettings) -> ChatModel {
        let chat = ChatModel(settings: settings)
        chat.messages = [
            Message(role: .user, content: "Hi! How do I undo the last git commit but keep the changes?"),
            Message(role: .assistant, content: "Run `git reset --soft HEAD~1`. The commit goes away and your changes stay staged, so you can fix them and commit again."),
            Message(role: .user, content: "And if I already pushed it?"),
        ]
        chat.failure = ChatFailure(ChatClient.ChatError.serverUnavailable)
        return chat
    }
}
#endif

struct ChatFailure: Equatable {
    let title: String
    let detail: String?
    let isServerSetup: Bool

    init(_ error: Error) {
        if let error = error as? ChatClient.ChatError {
            title = error.errorDescription ?? "Something went wrong"
            detail = error.recoverySuggestion
            if case .serverUnavailable = error { isServerSetup = true } else { isServerSetup = false }
        } else {
            title = "Something went wrong"
            detail = error.localizedDescription
            isServerSetup = false
        }
    }
}
