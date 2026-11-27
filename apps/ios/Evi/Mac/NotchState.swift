import Foundation

struct ChatActivity: Equatable {
    let id: UUID
    let title: String
    let isThinking: Bool
    let lastQuestion: String?
    let lastReplyID: UUID?
    let lastReply: String?
    let errorText: String?

    init(_ chat: ChatModel) {
        id = chat.id
        title = chat.title
        isThinking = chat.isThinking
        lastQuestion = chat.messages.last { $0.role == .user }?.content
        let reply = chat.messages.last { $0.role == .assistant }
        lastReplyID = reply?.id
        lastReply = reply?.content
        errorText = chat.errorText
    }
}

struct NotchAnnouncement: Equatable, Identifiable {
    let chatID: UUID
    let title: String
    let question: String?
    let text: String
    let fullText: String
    let isError: Bool
    let isAsk: Bool

    var id: UUID { chatID }
}

enum NotchPhase: Equatable {
    case idle
    case thinking(count: Int)
    case asking
    case finished(NotchAnnouncement)
    case approval(Approval, waiting: Int)

    var isInteractive: Bool {
        switch self {
        case .idle, .thinking: false
        case .asking, .finished, .approval: true
        }
    }
}

struct NotchState: Equatable {
    var isEnabled = true
    private(set) var isAppInFront = false
    var thinkingCount = 0
    var isAsking = false
    var approvals: [Approval] = []
    var announcements: [NotchAnnouncement] = []

    // Whatever needs you wins: an approval blocks the agent, a question is being typed, a reply is just news.
    var phase: NotchPhase {
        guard isEnabled else { return .idle }
        if let approval = approvals.first { return .approval(approval, waiting: approvals.count - 1) }
        // With the chat window in front everything else is already on screen; approvals have no other place yet.
        guard !isAppInFront else { return .idle }
        if isAsking { return .asking }
        if let announcement = announcements.first { return .finished(announcement) }
        return thinkingCount > 0 ? .thinking(count: thinkingCount) : .idle
    }

    mutating func announce(_ fresh: [NotchAnnouncement]) {
        for announcement in fresh {
            announcements.removeAll { $0.chatID == announcement.chatID }
            announcements.append(announcement)
        }
    }

    // A quick question's answer lives only in the notch, so it waits until the app steps back.
    mutating func setAppInFront(_ inFront: Bool) {
        isAppInFront = inFront
        guard inFront else { return }
        isAsking = false
        announcements.removeAll { !$0.isAsk }
    }

    mutating func keepChats(_ ids: Set<UUID>) {
        announcements.removeAll { !ids.contains($0.chatID) }
    }

    static func announcements(
        previous: [UUID: ChatActivity],
        current: [ChatActivity],
        askChatID: UUID,
        isOnScreen: (UUID) -> Bool
    ) -> [NotchAnnouncement] {
        current.compactMap { chat in
            guard previous[chat.id]?.isThinking == true, !chat.isThinking else { return nil }
            let isAsk = chat.id == askChatID
            guard isAsk || !isOnScreen(chat.id) else { return nil }

            if let error = chat.errorText {
                return NotchAnnouncement(chatID: chat.id, title: chat.title, question: chat.lastQuestion,
                                         text: error, fullText: error, isError: true, isAsk: isAsk)
            }
            guard let reply = chat.lastReply, chat.lastReplyID != previous[chat.id]?.lastReplyID else { return nil }
            return NotchAnnouncement(chatID: chat.id, title: chat.title, question: chat.lastQuestion,
                                     text: preview(reply), fullText: reply, isError: false, isAsk: isAsk)
        }
    }

    static func preview(_ markdown: String) -> String {
        markdown
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") }
            .map { $0.replacing(/^(#{1,6}|>|[-*+]|\d+\.)\s+/, with: "") }
            .joined(separator: " ")
            .replacing(/\*\*|__|`/, with: "")
    }
}
