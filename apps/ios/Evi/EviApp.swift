import SwiftUI

@main
struct EviApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private var store: ChatStore { appDelegate.store }
    private var calendar: CalendarStore { appDelegate.calendar }
    private var connectors: ConnectorStore { appDelegate.connectors }
    #else
    @State private var store = ChatStore(authentication: true)
    @State private var calendar = CalendarStore()
    @State private var connectors = ConnectorStore()
    #endif

    var body: some Scene {
        WindowGroup("Evi", id: "main") {
            RootView(store: store, calendar: calendar, connectors: connectors)
                .environment(store.models)
                .environment(store)
                .environment(connectors)
                #if os(macOS)
                .background(OpenWindowCapture { appDelegate.openWindow = $0 })
                #endif
                #if os(iOS)
                // Set on the window, not with preferredColorScheme, so sheets and menus follow too.
                .onChange(of: store.settings.appearance, initial: true) { _, appearance in
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                        scene.windows.forEach { $0.overrideUserInterfaceStyle = appearance.interfaceStyle }
                    }
                }
                #endif
        }
        .commands {
            ChatCommands(store: store)
        }

        #if os(macOS)
        Settings {
            SettingsView(settings: store.settings)
                .environment(store.models)
        }
        #endif
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ChatStore(authentication: true)
    let calendar = CalendarStore()
    let connectors: ConnectorStore = {
        #if DEBUG
        // `-EviDemoConnectors YES` shows sample servers from a throwaway file, never the real config.
        if UserDefaults.standard.bool(forKey: "EviDemoConnectors") {
            let store = ConnectorStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "demo-connectors-\(UUID().uuidString).json"))
            for entry in CatalogEntry.all where ["filesystem", "github"].contains(entry.id) { store.add(entry.template) }
            store.add(MCPServer(name: "linear", transport: .remote(url: URL(string: "https://mcp.linear.app/sse")!, headers: [:])))
            return store
        }
        #endif
        return ConnectorStore()
    }()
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
    @Environment(\.openSettings) private var openSettings
    let onCapture: (OpenWindowAction) -> Void

    var body: some View {
        Color.clear.onAppear {
            onCapture(openWindow)
            #if DEBUG
            // `-EviOpenSettings YES` opens the Settings window on launch, for screenshots.
            if UserDefaults.standard.bool(forKey: "EviOpenSettings") { openSettings() }
            #endif
        }
    }
}
#endif

extension Appearance {
    #if os(iOS)
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
    #endif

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
