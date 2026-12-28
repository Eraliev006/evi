#if os(macOS)
import AppKit
import SwiftUI

final class QuickPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class QuickPanelController: NSObject, NSWindowDelegate {
    private let store: ChatStore
    private let openMainWindow: () -> Void
    private var chat: ChatModel
    private var panel: QuickPanel?
    private var hotKey: GlobalHotKey?
    private var shortcutChanges: Task<Void, Never>?

    init(store: ChatStore, openMainWindow: @escaping () -> Void) {
        self.store = store
        self.openMainWindow = openMainWindow
        chat = ChatModel(settings: store.settings)
        super.init()
        let settings = store.settings
        shortcutChanges = Task { [weak self] in
            for await shortcut in Observations({ settings.quickShortcut }) {
                self?.register(shortcut)
            }
        }
    }

    private func register(_ shortcut: QuickShortcut) {
        hotKey = nil
        guard let key = shortcut.carbonKey else {
            store.settings.isQuickShortcutTaken = false
            return
        }
        hotKey = GlobalHotKey(keyCode: key.keyCode, modifiers: key.modifiers) { [weak self] in
            self?.toggle()
        }
        store.settings.isQuickShortcutTaken = hotKey == nil
    }

    func toggle() {
        if panel?.isVisible == true { hide() } else { show() }
    }

    func show() {
        if let session = store.settings.authSession, session.phase != .signedIn { hide(); openMainWindow(); return }
        if chat.isEmpty { chat.model = store.settings.defaultModel }
        let panel = panel ?? makePanel()
        self.panel = panel
        position(panel)
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    private func openInApp() {
        guard store.settings.authSession == nil || store.settings.authSession?.phase == .signedIn else { hide(); openMainWindow(); return }
        hide()
        store.adopt(chat)
        chat = ChatModel(settings: store.settings)
        panel?.contentViewController = makeContent()
        openMainWindow()
    }

    private func makePanel() -> QuickPanel {
        let panel = QuickPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary]
        panel.delegate = self
        panel.contentViewController = makeContent()
        return panel
    }

    private func makeContent() -> NSViewController {
        let controller = NSHostingController(rootView: QuickChatView(
            model: chat,
            session: store.settings.authSession,
            onClose: { [weak self] in self?.hide() },
            onOpenInApp: { [weak self] in self?.openInApp() }
        ))
        controller.sizingOptions = [.preferredContentSize]
        return controller
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        if let fitting = panel.contentViewController?.view.fittingSize, fitting.width > 0 {
            panel.setContentSize(fitting)
        }
        let size = panel.frame.size
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.minY + screen.height * 0.72 - size.height)
        panel.setFrameOrigin(origin)
    }
}
#endif
