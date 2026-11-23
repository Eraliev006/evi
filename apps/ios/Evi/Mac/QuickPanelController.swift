#if os(macOS)
import AppKit
import Carbon.HIToolbox
import SwiftUI

final class QuickPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class QuickPanelController: NSObject, NSWindowDelegate {
    static let shortcutLabel = "⌥E"

    private let store: ChatStore
    private let openMainWindow: () -> Void
    private var chat = ChatModel()
    private var panel: QuickPanel?
    private var hotKey: GlobalHotKey?

    init(store: ChatStore, openMainWindow: @escaping () -> Void) {
        self.store = store
        self.openMainWindow = openMainWindow
        super.init()
        hotKey = GlobalHotKey(keyCode: kVK_ANSI_E, modifiers: optionKey) { [weak self] in
            self?.toggle()
        }
    }

    func toggle() {
        if panel?.isVisible == true { hide() } else { show() }
    }

    func show() {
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
        hide()
        store.adopt(chat)
        chat = ChatModel()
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
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.contentViewController = makeContent()
        return panel
    }

    private func makeContent() -> NSViewController {
        let controller = NSHostingController(rootView: QuickChatView(
            model: chat,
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
