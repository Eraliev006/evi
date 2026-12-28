#if os(macOS)
import AppKit
import SwiftUI

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    // AppKit pushes windows below the menu bar by default; the notch lives inside it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class NotchHostingView<Content: View>: NSHostingView<Content> {
    var onHover: ((Bool) -> Void)?
    private var trackingArea: NSTrackingArea?

    // The app is usually in the background, so the first click must reach the buttons.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover?(false)
    }
}

final class NotchController: NSObject, NSWindowDelegate {
    private struct Snapshot: Equatable {
        let isEnabled: Bool
        let chats: [ChatActivity]
        let approvals: [Approval]
        let sessionRevision: UUID?
    }

    private let store: ChatStore
    private let openChat: (UUID) -> Void
    private let model: NotchModel
    private var state = NotchState() {
        didSet { if state.phase != oldValue.phase { render() } }
    }

    private var chats: [UUID: ChatActivity] = [:]
    private var panel: NotchPanel?
    private var hoverZone = NSRect.zero
    private var isHovering = false
    private var dismissingID: UUID?
    private var dismissal: Task<Void, Never>?
    private var leaving: Task<Void, Never>?
    private var hiding: Task<Void, Never>?
    private var resizing: Task<Void, Never>?
    private var hoverIntent: Task<Void, Never>?
    private var observers: [Task<Void, Never>] = []
    private var mouseMonitor: Any?
    private var mousePolling: Timer?
    #if DEBUG
    private var isDemo = false
    #endif

    init(store: ChatStore, openChat: @escaping (UUID) -> Void) {
        self.store = store
        self.openChat = openChat
        model = NotchModel(askChat: ChatModel(settings: store.settings))
        super.init()

        let model = model
        observers.append(Task { [weak self] in
            for await snapshot in Observations({
                Snapshot(
                    isEnabled: store.settings.showsNotchActivity && (store.settings.authSession == nil || store.settings.authSession?.phase == .signedIn),
                    chats: (store.chats + [model.askChat]).map(ChatActivity.init),
                    approvals: store.approvals,
                    sessionRevision: store.settings.authSession?.revision
                )
            }) {
                self?.update(snapshot)
            }
        })
        observers.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didChangeScreenParametersNotification) {
                self?.updateGeometry()
            }
        })
        let frontChanges: [Notification.Name] = [
            NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
            NSWindow.didBecomeKeyNotification, NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification,
        ]
        for name in frontChanges {
            observers.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name) {
                    // willClose fires while the window is still visible.
                    await Task.yield()
                    self?.refreshAppInFront()
                }
            })
        }

        // Global monitors only see other apps' events, so a light poll covers the time Evi itself is in front.
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseMoved() }
        }
        mousePolling = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if NSApp.isActive { self?.mouseMoved() }
            }
        }

        updateGeometry()

        #if DEBUG
        if UserDefaults.standard.bool(forKey: "EviNotchDemo") { runDemo() }
        #endif
        refreshAppInFront()
    }

    // MARK: - State

    private var sessionRevision: UUID?
    private func update(_ snapshot: Snapshot) {
        if sessionRevision != snapshot.sessionRevision {
            sessionRevision = snapshot.sessionRevision
            state = NotchState()
            chats = [:]
        }
        let previous = chats
        chats = Dictionary(snapshot.chats.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let fresh = NotchState.announcements(
            previous: previous, current: snapshot.chats, askChatID: model.askChat.id, isOnScreen: isOnScreen
        )

        var next = state
        next.isEnabled = snapshot.isEnabled
        next.thinkingCount = snapshot.chats.filter(\.isThinking).count
        next.approvals = snapshot.approvals
        next.keepChats(Set(chats.keys))
        next.announce(fresh)
        state = next
    }

    private func isOnScreen(_: UUID) -> Bool {
        state.isAppInFront
    }

    private func refreshAppInFront() {
        #if DEBUG
        if isDemo { return }
        #endif
        let window = NSApp.mainChatWindow
        let inFront = NSApp.isActive && window?.isVisible == true && window?.isMiniaturized == false
        if inFront != state.isAppInFront { state.setAppInFront(inFront) }
    }

    private var canOpenAsk: Bool {
        guard state.isEnabled, !state.isAppInFront, !model.askChat.isThinking else { return false }
        switch state.phase {
        case .idle, .thinking: return true
        case .asking, .finished, .approval: return false
        }
    }

    // MARK: - Actions

    private func openAsk() {
        guard store.settings.authSession == nil || store.settings.authSession?.phase == .signedIn else { return }
        state.isAsking = true
    }

    private func closeAsk() {
        state.isAsking = false
    }

    private func submitAsk() {
        guard model.askChat.canSend else { return }
        model.askChat.submit()
        state.isAsking = false
    }

    private func followUp() {
        state.announcements.removeAll { $0.chatID == model.askChat.id }
        state.isAsking = true
    }

    private func openAskInApp() {
        let chat = model.askChat
        state.announcements.removeAll { $0.chatID == chat.id }
        store.adopt(chat)
        model.askChat = ChatModel(settings: store.settings)
        openChat(chat.id)
    }

    private func openFinished(_ id: UUID) {
        state.announcements.removeAll { $0.chatID == id }
        if store.chat(id: id) != nil { openChat(id) }
    }

    private func resolve(_ approval: Approval, _ decision: Approval.Decision) {
        store.resolve(approval, with: decision)
    }

    // MARK: - Hover

    private func mouseMoved() {
        guard hoverZone.contains(NSEvent.mouseLocation), canOpenAsk else {
            hoverIntent?.cancel()
            hoverIntent = nil
            return
        }
        guard hoverIntent == nil else { return }
        // A short dwell, so sweeping the pointer across the menu bar doesn't pop the field open.
        hoverIntent = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard let self, !Task.isCancelled else { return }
            hoverIntent = nil
            if hoverZone.contains(NSEvent.mouseLocation), canOpenAsk { openAsk() }
        }
    }

    private func panelHover(_ inside: Bool) {
        isHovering = inside
        leaving?.cancel()
        if inside {
            dismissal?.cancel()
            dismissingID = nil
            if case .approval = state.phase { panel?.makeKey() }
            return
        }
        switch state.phase {
        case .asking:
            guard model.askChat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            leaving = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard let self, !Task.isCancelled else { return }
                closeAsk()
            }
        case .finished(let announcement):
            scheduleDismissal(of: announcement, after: .seconds(1.5))
        case .approval:
            releaseKey()
        case .idle, .thinking:
            break
        }
    }

    // MARK: - Dismissal

    private func syncDismissal(for phase: NotchPhase) {
        guard case .finished(let announcement) = phase else {
            dismissal?.cancel()
            dismissingID = nil
            return
        }
        guard announcement.chatID != dismissingID, !isHovering else { return }
        scheduleDismissal(of: announcement, after: announcement.isAsk ? .seconds(15) : .seconds(5))
    }

    private func scheduleDismissal(of announcement: NotchAnnouncement, after delay: Duration) {
        dismissal?.cancel()
        dismissingID = announcement.chatID
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            dismissingID = nil
            state.announcements.removeAll { $0.chatID == announcement.chatID }
        }
    }

    // MARK: - Rendering

    private var motion: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .easeInOut(duration: 0.2)
            : .spring(duration: 0.32, bounce: 0.14)
    }

    private func render() {
        let phase = state.phase
        syncDismissal(for: phase)
        hiding?.cancel()

        guard phase != .idle else {
            close()
            return
        }

        let panel = panel ?? makePanel()
        panel.ignoresMouseEvents = !phase.isInteractive
        let opening = !(panel.isVisible && model.isOpen)
        // Resizing a window mid-animation makes the window server redraw it and the motion stutters,
        // so the window is grown to fit before the animation starts and trimmed after it ends.
        reserve(estimatedSize(for: phase), in: panel, from: opening ? closedSize : panel.frame.size)

        if !opening {
            withAnimation(motion) { model.phase = phase }
        } else {
            model.isOpen = false
            model.phase = phase
            panel.orderFrontRegardless()
            // The first frame is drawn at notch size, so the opening has something to grow from.
            Task { @MainActor [weak self] in
                guard let self, state.phase != .idle else { return }
                withAnimation(motion) { self.model.isOpen = true }
            }
        }

        switch phase {
        case .asking:
            #if DEBUG
            if isDemo { break }
            #endif
            panel.makeKey()
        case .approval:
            break
        case .idle, .thinking, .finished:
            releaseKey()
        }
    }

    private func close() {
        resizing?.cancel()
        withAnimation(.easeOut(duration: 0.18)) { model.isOpen = false }
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            guard let self, !Task.isCancelled else { return }
            panel?.orderOut(nil)
            model.phase = .idle
        }
    }

    // Typing goes back to whatever app the user was in, without hiding the panel (that made it blink).
    private func releaseKey() {
        guard let panel, panel.isKeyWindow else { return }
        if NSApp.isActive {
            NSApp.mainChatWindow?.makeKey()
        } else {
            NSWorkspace.shared.frontmostApplication?.activate()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if state.isAsking { closeAsk() }
    }

    // MARK: - Geometry

    private var closedSize: CGSize {
        CGSize(width: model.notch.width + 2 * NotchView.ear, height: model.notch.height)
    }

    // Resizing the window inside SwiftUI's layout pass sends AppKit into an endless constraints loop.
    private func contentSized(_ size: CGSize) {
        Task { @MainActor [weak self] in self?.fit(size) }
    }

    // Grow the window right away, shrink it after the animation, so the content is never clipped.
    private func fit(_ size: CGSize) {
        guard let panel else { return }
        resizing?.cancel()
        let current = panel.frame.size
        let grown = CGSize(width: max(size.width, current.width), height: max(size.height, current.height))
        if grown != current { position(panel, size: grown) }
        guard grown != size else { return }
        resizing = Task { [weak self, weak panel] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, let panel, !Task.isCancelled else { return }
            position(panel, size: size)
        }
    }

    private func reserve(_ size: CGSize, in panel: NSPanel, from current: CGSize) {
        resizing?.cancel()
        position(panel, size: CGSize(width: max(size.width, current.width), height: max(size.height, current.height)))
    }

    private func estimatedSize(for phase: NotchPhase) -> CGSize {
        let notch = model.notch
        let ears = 2 * NotchView.ear
        switch phase {
        case .idle:
            return closedSize
        case .thinking:
            return CGSize(width: notch.width + ears + 2 * NotchView.wing, height: notch.height)
        case .asking:
            return CGSize(width: NotchView.askWidth + ears, height: notch.height + 120)
        case .finished(let announcement) where announcement.isAsk:
            return CGSize(width: NotchView.askWidth + ears, height: notch.height + 330)
        case .finished:
            return CGSize(width: NotchView.finishedWidth + ears, height: notch.height + 120)
        case .approval:
            return CGSize(width: NotchView.approvalWidth + ears, height: notch.height + 290)
        }
    }

    private func position(_ panel: NSPanel, size: CGSize) {
        guard let screen = Self.notchScreen else { return }
        let frame = NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
                           width: size.width, height: size.height)
        panel.setFrame(frame, display: false)
    }

    private func updateGeometry() {
        guard let screen = Self.notchScreen else { return }
        model.notch = Self.notchSize(on: screen)
        hoverZone = NSRect(x: screen.frame.midX - model.notch.width / 2, y: screen.frame.maxY - model.notch.height,
                           width: model.notch.width, height: model.notch.height)
        if let panel { position(panel, size: panel.frame.size) }
    }

    private static var notchScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private static func notchSize(on screen: NSScreen) -> CGSize {
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            return CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return CGSize(width: 180, height: menuBar > 0 ? menuBar : 24)
    }

    private func makePanel() -> NotchPanel {
        let panel = NotchPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.delegate = self

        let host = NotchHostingView(rootView: NotchView(model: model, actions: NotchActions(
            openChat: { [weak self] in self?.openFinished($0) },
            submitAsk: { [weak self] in self?.submitAsk() },
            closeAsk: { [weak self] in self?.closeAsk() },
            followUp: { [weak self] in self?.followUp() },
            openAskInApp: { [weak self] in self?.openAskInApp() },
            resolve: { [weak self] in self?.resolve($0, $1) },
            contentSized: { [weak self] in self?.contentSized($0) }
        )).environment(store.models))
        host.sizingOptions = []
        host.onHover = { [weak self] in self?.panelHover($0) }
        // As a window's content view, NSHostingView fights the window over its size and loops until AppKit crashes.
        let container = NSView()
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        self.panel = panel
        return panel
    }

    #if DEBUG
    // Launch with `-EviNotchDemo YES` to walk through every state, handy for screenshots and the demo video.
    private func runDemo() {
        isDemo = true
        Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(1))
            state.thinkingCount = 1
            try? await Task.sleep(for: .seconds(2.5))

            model.askChat.draft = "How do I undo the last git commit but keep the changes?"
            state.isAsking = true
            try? await Task.sleep(for: .seconds(3))
            model.askChat.draft = ""
            state.isAsking = false
            state.announce([NotchAnnouncement(
                chatID: model.askChat.id, title: "New chat",
                question: "How do I undo the last git commit but keep the changes?",
                text: "Run git reset --soft HEAD~1. The commit goes away and your changes stay staged, so you can fix them and commit again.",
                fullText: "Run `git reset --soft HEAD~1`.", isError: false, isAsk: true
            )])
            try? await Task.sleep(for: .seconds(4))

            store.requestApproval(Approval(
                chatID: nil, chatTitle: "Fix the failing chat test",
                command: "pnpm test --filter server -- chat.service",
                reason: "To check whether the timeout fix makes the test pass.",
                directory: "~/Desktop/ev-harness"
            ))
            try? await Task.sleep(for: .seconds(5))
            if let approval = store.approvals.first { store.resolve(approval, with: .deny) }
            state.announcements = []
            try? await Task.sleep(for: .seconds(1))

            if let chat = store.chats.first {
                state.announce([NotchAnnouncement(
                    chatID: chat.id, title: "Draft an X post", question: nil,
                    text: "The server isn't responding. Make sure pnpm dev and Ollama are running.",
                    fullText: "", isError: true, isAsk: false
                )])
            }
            try? await Task.sleep(for: .seconds(4))
            state.announcements = []
            state.thinkingCount = 0
            isDemo = false
        }
    }
    #endif
}
#endif
