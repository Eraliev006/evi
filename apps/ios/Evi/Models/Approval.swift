import Foundation

struct Approval: Identifiable, Equatable {
    enum Decision {
        case allow, deny, alwaysAllowInChat
    }

    let id = UUID()
    let chatID: UUID?
    let chatTitle: String
    let command: String
    let reason: String
    let directory: String
}
