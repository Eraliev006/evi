import Foundation
import Observation

enum SidebarItem: Hashable {
    case agents
    case calendar
    case connectors
    case knowledge
    case chat(UUID)
}

// Local drafts coexist with lazily loaded server conversations.
@Observable
final class ChatStore {
    let settings: AppSettings
    let models: ModelCatalog
    private(set) var chats: [ChatModel]
    private(set) var approvals: [Approval] = []
    var selection: SidebarItem?

    init(settings: AppSettings = AppSettings(), authentication: Bool = false) {
        self.settings = settings
        if authentication { settings.authSession = AuthSession(settings: settings) }
        models = ModelCatalog(settings: settings)
        let first = ChatModel(settings: settings)
        chats = [first]
        selection = .chat(first.id)
        settings.authSession?.onInvalidate = { [weak self] keepingDraft in
            guard let self else { return }
            self.approvals = []
            self.listOperation = UUID()
            self.isLoadingChats = false
            self.chatsError = nil
            if !keepingDraft {
                self.chats = [ChatModel(settings: self.settings)]
                self.selection = .chat(self.chats[0].id)
            }
        }
        #if DEBUG
        // Launch with `-EviDemoChat YES` for a ready conversation with a failed reply: screenshots, layout checks.
        if UserDefaults.standard.bool(forKey: "EviDemoChat") {
            let demo = ChatModel.demo(settings: settings)
            chats = [demo]
            selection = .chat(demo.id)
        }
        // `-EviSection calendar` or `-EviSection connectors` opens straight on that section.
        switch UserDefaults.standard.string(forKey: "EviSection") {
        case "calendar": selection = .calendar
        case "connectors": selection = .connectors
        case "agents": selection = .agents
        default: break
        }
        // `-EviDemoApproval YES` queues a sample approval request, for the phone and notch layouts.
        if UserDefaults.standard.bool(forKey: "EviDemoApproval") {
            approvals = [Approval(chatID: nil, chatTitle: "New chat", command: "git push origin main",
                                  reason: "Evi wants to publish your commits.", directory: "~/evi-workspace")]
        }
        #endif
    }

    private var listOperation = UUID()
    private(set) var isLoadingChats = false
    private(set) var chatsError: String?

    func refreshChats(transport: URLSession = .shared) async {
        guard let session = settings.authSession, session.phase == .signedIn,
              let url = AppSettings.endpoint(settings.serverURL) else { return }
        let operation = UUID()
        listOperation = operation
        isLoadingChats = true
        chatsError = nil
        defer { if operation == listOperation { isLoadingChats = false } }
        do {
            let credential = try session.grant(for: url)
            let client = ChatClient(baseURL: url, credential: credential, authSession: session, session: transport)
            let saved = try await client.chats()
            try Task.checkCancellation()
            guard operation == listOperation, session.phase == .signedIn else { return }
            let remote = saved.map { saved in
                chats.first { $0.serverChatId?.lowercased() == saved.id.uuidString.lowercased() }
                    ?? ChatModel(settings: settings, saved: saved, serverURL: url)
            }
            let retained = chats.filter { chat in
                !remote.contains { $0.id == chat.id }
            }
            chats = retained + remote
        } catch {
            guard operation == listOperation, !Task.isCancelled else { return }
            chatsError = error.localizedDescription
        }
    }

    func chat(id: UUID) -> ChatModel? {
        chats.first { $0.id == id }
    }

    func newChat() {
        if let empty = chats.first(where: \.isEmpty) {
            empty.model = settings.defaultModel
            selection = .chat(empty.id)
            return
        }
        let chat = ChatModel(settings: settings)
        chats.insert(chat, at: 0)
        selection = .chat(chat.id)
    }

    func adopt(_ chat: ChatModel) {
        chats.removeAll { $0.isEmpty }
        chats.insert(chat, at: 0)
        selection = .chat(chat.id)
    }

    func delete(_ chat: ChatModel) {
        chat.stop()
        chats.removeAll { $0.id == chat.id }
        if chats.isEmpty { chats = [ChatModel(settings: settings)] }
        if case .chat(let id) = selection, id == chat.id {
            selection = .chat(chats[0].id)
        }
    }

    func requestApproval(_ approval: Approval) {
        approvals.append(approval)
    }

    // The server can't ask for approvals yet (task 3.4), so a decision only closes the request for now.
    func resolve(_ approval: Approval, with decision: Approval.Decision) {
        approvals.removeAll { $0.id == approval.id }
    }
}
