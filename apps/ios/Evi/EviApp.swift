import SwiftUI

@main
struct EviApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private var store: ChatStore { appDelegate.store }
    private var calendar: CalendarStore { appDelegate.calendar }
    #else
    @State private var store = ChatStore()
    @State private var calendar = CalendarStore()
    #endif

    var body: some Scene {
        WindowGroup("Evi", id: "main") {
            RootView(store: store, calendar: calendar)
                #if os(macOS)
                .background(OpenWindowCapture { appDelegate.openWindow = $0 })
                #endif
                #if os(iOS)
                .preferredColorScheme(store.settings.appearance.colorScheme)
                #endif
        }
        .commands {
            ChatCommands(store: store)
        }

        #if os(macOS)
        Settings {
            SettingsView(settings: store.settings)
        }
        #endif
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ChatStore()
    let calendar = CalendarStore()
    var openWindow: OpenWindowAction?
    private var quickPanel: QuickPanelController?
    private var notch: NotchController?
    private var appearanceChanges: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = store.settings
        NSApp.appearance = settings.appearance.nsAppearance
        // NSApp.appearance also covers the quick panel and Settings, which preferredColorScheme can't reach.
        appearanceChanges = Task {
            for await appearance in Observations({ settings.appearance }) {
                NSApp.appearance = appearance.nsAppearance
            }
        }
        quickPanel = QuickPanelController(store: store) { [weak self] in
            self?.showMainWindow()
        }
        notch = NotchController(store: store) { [weak self] id in
            self?.store.selection = .chat(id)
            self?.showMainWindow()
        }
    }

    private func showMainWindow() {
        NSApp.activate()
        if let window = NSApp.mainChatWindow, window.isVisible || window.isMiniaturized {
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow?(id: "main")
        }
    }
}

extension NSApplication {
    // SwiftUI names WindowGroup windows after the scene id: "main-AppWindow-1".
    var mainChatWindow: NSWindow? {
        windows.first { $0.identifier?.rawValue.hasPrefix("main") == true }
    }
}

// OpenWindowAction only lives in the SwiftUI environment; this hands it to the AppDelegate.
private struct OpenWindowCapture: View {
    @Environment(\.openWindow) private var openWindow
    let onCapture: (OpenWindowAction) -> Void

    var body: some View {
        Color.clear.onAppear { onCapture(openWindow) }
    }
}
#endif

extension Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    #if os(macOS)
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
    #endif
}
