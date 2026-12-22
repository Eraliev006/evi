import Foundation
import Observation

enum SidebarItem: Hashable {
    case agents
    case calendar
    case connectors
    case knowledge
    case chat(UUID)
}

// Chats live in memory for now; MongoDB history comes with task 3.3.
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
        settings.authSession?.onInvalidate = { [weak self] in self?.approvals = [] }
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
