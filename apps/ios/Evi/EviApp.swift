import SwiftUI

@main
struct EviApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private var store: ChatStore { appDelegate.store }
    #else
    @State private var store = ChatStore()
    #endif

    var body: some Scene {
        WindowGroup("Evi", id: "main") {
            RootView(store: store)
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
    private var quickPanel: QuickPanelController?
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
        quickPanel = QuickPanelController(store: store) {
            NSApp.activate()
            NSApp.windows
                .first { !($0 is QuickPanel) && $0.canBecomeMain }?
                .makeKeyAndOrderFront(nil)
        }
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
