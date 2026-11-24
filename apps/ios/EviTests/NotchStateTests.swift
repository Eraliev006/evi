import Foundation
import Testing
@testable import Evi

@Suite struct NotchStateTests {
    private let chatID = UUID()
    private let askID = UUID()

    private func announcement(_ id: UUID, isAsk: Bool = false) -> NotchAnnouncement {
        NotchAnnouncement(chatID: id, title: "Chat", question: nil, text: "Hi", fullText: "Hi", isError: false, isAsk: isAsk)
    }

    private func approval() -> Approval {
        Approval(chatID: nil, chatTitle: "Fix tests", command: "pnpm test", reason: "Check it.", directory: "~")
    }

    @Test func idleWhenNothingHappens() {
        #expect(NotchState().phase == .idle)
    }

    @Test func showsThinkingCount() {
        var state = NotchState()
        state.thinkingCount = 2
        #expect(state.phase == .thinking(count: 2))
    }

    @Test func approvalBeatsEverything() {
        var state = NotchState()
        state.thinkingCount = 1
        state.isAsking = true
        state.announce([announcement(chatID)])
        let first = approval()
        state.approvals = [first, approval()]

        #expect(state.phase == .approval(first, waiting: 1))
    }

    @Test func askingBeatsAnnouncements() {
        var state = NotchState()
        state.announce([announcement(chatID)])
        state.isAsking = true
        #expect(state.phase == .asking)
    }

    @Test func announcementsQueueInsteadOfOverwriting() {
        var state = NotchState()
        let other = UUID()
        state.announce([announcement(chatID), announcement(other)])

        #expect(state.phase == .finished(announcement(chatID)))
        state.announcements.removeFirst()
        #expect(state.phase == .finished(announcement(other)))
    }

    @Test func newReplyFromSameChatReplacesTheOldOne() {
        var state = NotchState()
        state.announce([announcement(chatID)])
        state.announce([announcement(chatID)])
        #expect(state.announcements.count == 1)
    }

    @Test func deletedChatsDropTheirAnnouncements() {
        var state = NotchState()
        state.announce([announcement(chatID), announcement(askID)])
        state.keepChats([askID])
        #expect(state.announcements.map(\.chatID) == [askID])
    }

    @Test func disabledHidesEverything() {
        var state = NotchState()
        state.approvals = [approval()]
        state.thinkingCount = 1
        state.isEnabled = false
        #expect(state.phase == .idle)
    }

    @Test func onlyThinkingPhasesIgnoreTheMouse() {
        #expect(!NotchPhase.idle.isInteractive)
        #expect(!NotchPhase.thinking(count: 1).isInteractive)
        #expect(NotchPhase.asking.isInteractive)
        #expect(NotchPhase.approval(approval(), waiting: 0).isInteractive)
    }

    @Test(arguments: [
        ("## Steps\n- run **git reset**\n- check `git log`", "Steps run git reset check git log"),
        ("Use snake_case names", "Use snake_case names"),
        ("```bash\nls\n```\nDone", "ls Done"),
        ("1. First\n2. Second", "First Second"),
    ])
    func previewStripsMarkdownOnly(source: String, expected: String) {
        #expect(NotchState.preview(source) == expected)
    }
}
