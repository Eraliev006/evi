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
        }
        .commands {
            ChatCommands(store: store)
        }
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ChatStore()
    private var quickPanel: QuickPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        quickPanel = QuickPanelController(store: store) {
            NSApp.activate()
            NSApp.windows
                .first { !($0 is QuickPanel) && $0.canBecomeMain }?
                .makeKeyAndOrderFront(nil)
        }
    }
}
#endif
