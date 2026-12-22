import Foundation
import Observation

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
    // How long each reply took, by message id. Only lives in memory: the server doesn't know about it.
    private(set) var thinkingTime: [UUID: Duration] = [:]
    var draft = ""
    // A model id from the server, or nil to leave the choice to it.
    var model: String?
    var mode: PermissionMode = .ask

    // The chat's id on the server, as the server returned it. `id` above is only for the UI and never leaves the app.
    // Nil until the first message goes out; once set, it is the only chat this conversation talks to.
    private(set) var serverChatId: String?

    private var chatServerURL: URL?
    private let settings: AppSettings
    private var pendingSend: ChatClient.SendRequest?
    private var request: Task<Void, Never>?
    // Chat creation survives Stop: if the server already made the chat, we must keep its id, not make a second one on Retry.
    private var generation = UUID()
    private var chatCreation: Task<String, Error>?

    init(settings: AppSettings) {
        self.settings = settings
        model = settings.defaultModel
        settings.authSession?.register(self)
    }

    private var savedTitle: String?
    private(set) var needsHistory = false
    private(set) var isLoadingHistory = false
    private(set) var historyError: String?

    convenience init(settings: AppSettings, saved: ChatClient.SavedChat, serverURL: URL) {
        self.init(settings: settings)
        serverChatId = saved.id.uuidString
        chatServerURL = serverURL
        savedTitle = saved.title
        needsHistory = true
    }

    func loadHistory(transport: URLSession = .shared) async {
        guard needsHistory, !isLoadingHistory, let serverChatId, let chatServerURL else { return }
        let generation = generation
        isLoadingHistory = true
        historyError = nil
        defer { isLoadingHistory = false }
        do {
            var historyClient = try client(for: chatServerURL)
            historyClient.session = transport
            let rows = try await historyClient.history(chatID: serverChatId)
            try Task.checkCancellation()
            guard generation == self.generation else { return }
            messages = rows.map { row in
                var message = Message(role: row.role, content: row.content)
                message.id = row.id
                return message
            }
            needsHistory = false
        } catch {
            guard generation == self.generation, !Task.isCancelled else { return }
            historyError = error.localizedDescription
        }
    }

    func resetAccount(keepingDraft: Bool) {
        if keepingDraft, draft.isEmpty, pendingSend != nil {
            draft = pendingSend?.messages.last(where: { $0.role == .user })?.content ?? ""
        }
        if !keepingDraft { draft = "" }
        generation = UUID(); request?.cancel(); chatCreation?.cancel()
        request = nil; chatCreation = nil; isThinking = false
        if keepingDraft {
            failure = ChatFailure(ChatClient.ChatError.unauthorized)
        } else {
            pendingSend = nil; serverChatId = nil; chatServerURL = nil
            messages = []; thinkingTime = [:]; failure = nil
        }
    }

    private func client(for url: URL) throws -> ChatClient {
        guard let session = settings.authSession else { return ChatClient(baseURL: url) }
        return ChatClient(baseURL: url, credential: try session.grant(for: url), authSession: session)
    }

    var errorText: String? { failure?.title }

    var title: String {
        guard let first = messages.first(where: { $0.role == .user }) else { return savedTitle ?? "New chat" }
        let text = first.content
        return text.count > 40 ? String(text.prefix(40)) + "…" : text
    }

    var isEmpty: Bool {
        serverChatId == nil && messages.isEmpty && !isThinking && failure == nil
    }

    var canSend: Bool {
        !needsHistory && !isLoadingHistory && (settings.authSession == nil || settings.authSession?.phase == .signedIn) && !isThinking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        if let pendingSend, failure?.title == ChatClient.ChatError.unauthorized.errorDescription,
           pendingSend.messages.last?.content == draft.trimmingCharacters(in: .whitespacesAndNewlines) {
            draft = ""
            requestReply(pendingSend)
            return
        }
        messages.append(Message(role: .user, content: draft.trimmingCharacters(in: .whitespacesAndNewlines)))
        draft = ""
        startSend()
    }

    func stop() {
        guard let activeRequest = request else { return }
        activeRequest.cancel()
        request = nil
        isThinking = false
        failure = ChatFailure(ChatClient.ChatError.cancelledSend)
    }

    func regenerate() {
        guard !isThinking else { return }
        while messages.last?.role == .assistant { messages.removeLast() }
        guard messages.last?.role == .user else { return }
        startSend()
    }

    func resend(_ message: Message, as text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message.role == .user, !text.isEmpty,
              let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        stop()
        messages.removeSubrange(index...)
        messages.append(Message(role: .user, content: text))
        startSend()
    }

    func retry() {
        guard !isThinking, let pendingSend else { return }
        requestReply(pendingSend)
    }

    private func startSend() {
        let send = ChatClient.SendRequest(messages: messages, model: model)
        pendingSend = send
        requestReply(send)
    }

    private func requestReply(_ send: ChatClient.SendRequest) {
        guard settings.authSession == nil || settings.authSession?.phase == .signedIn else { return }
        failure = nil
        isThinking = true
        let serverURL = AppSettings.endpoint(settings.serverURL) ?? settings.serverBaseURL
        let start = ContinuousClock.now
        request = Task {
            defer {
                if !Task.isCancelled {
                    request = nil
                    isThinking = false
                }
            }
            do {
                try Task.checkCancellation()
                let chatID = try await serverChat(using: client(for: serverURL))
                try Task.checkCancellation()
                let client = try client(for: chatServerURL ?? serverURL)
                let reply = try await client.send(send, chatID: chatID)
                try Task.checkCancellation()
                thinkingTime[reply.id] = ContinuousClock.now - start
                messages.append(reply)
                pendingSend = nil
            } catch {
                guard !Task.isCancelled else { return }
                if case ChatClient.ChatError.generationFailed = error {
                    pendingSend = nil
                }
                failure = ChatFailure(error)
            }
        }
    }

    private func serverChat(using client: ChatClient) async throws -> String {
        if let serverChatId { return serverChatId }
        if let chatCreation { return try await chatCreation.value }

        let title = title, generation = generation
        let creation = Task {
            defer { chatCreation = nil }
            let id = try await client.createChat(title: title)
            guard generation == self.generation else { throw CancellationError() }
            chatServerURL = client.baseURL
            serverChatId = id
            return id
        }
        chatCreation = creation
        return try await creation.value
    }
}

#if DEBUG
extension ChatModel {
    static func demo(settings: AppSettings) -> ChatModel {
        let chat = ChatModel(settings: settings)
        chat.messages = [
            Message(role: .tool, toolName: "read_file", content: "docs/git-cheatsheet.md: reset --soft keeps the changes staged"),
            Message(role: .user, content: "Hi! How do I undo the last git commit but keep the changes?"),
            Message(role: .assistant, content: "Run `git reset --soft HEAD~1`. The commit goes away and your changes stay staged, so you can fix them and commit again."),
            Message(role: .user, content: "And if I already pushed it?"),
        ]
        if let reply = chat.messages.first(where: { $0.role == .assistant }) { chat.thinkingTime[reply.id] = .seconds(4) }
        chat.failure = ChatFailure(ChatClient.ChatError.serverUnavailable)
        return chat
    }
}
#endif

struct ChatFailure: Equatable {
    let title: String
    let detail: String?
    let isServerSetup: Bool
    var needsNewGeneration = false

    init(_ error: Error) {
        if let error = error as? ChatClient.ChatError {
            if case .generationFailed = error { needsNewGeneration = true }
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
