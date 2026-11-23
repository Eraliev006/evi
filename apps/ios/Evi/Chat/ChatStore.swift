import Foundation
import Observation

enum SidebarItem: Hashable {
    case agents
    case schedule
    case knowledge
    case chat(UUID)
}

// Chats live in memory for now; MongoDB history comes with task 3.3.
@Observable
final class ChatStore {
    private(set) var chats: [ChatModel]
    var selection: SidebarItem?

    init() {
        let first = ChatModel()
        chats = [first]
        selection = .chat(first.id)
    }

    func chat(id: UUID) -> ChatModel? {
        chats.first { $0.id == id }
    }

    func newChat() {
        if let empty = chats.first(where: \.isEmpty) {
            selection = .chat(empty.id)
            return
        }
        let chat = ChatModel()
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
        if chats.isEmpty { chats = [ChatModel()] }
        if case .chat(let id) = selection, id == chat.id {
            selection = .chat(chats[0].id)
        }
    }
}
