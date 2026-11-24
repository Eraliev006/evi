#if os(macOS)
import SwiftUI

struct SettingsWindow: View {
    let settings: AppSettings
    let connectors: ConnectorStore
    // `-EviSettingsTab connectors` opens Settings on that tab, for screenshots.
    @State private var tab = UserDefaults.standard.string(forKey: "EviSettingsTab") ?? "general"

    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gearshape", value: "general") {
                SettingsView(settings: settings)
            }
            Tab("Connectors", systemImage: "puzzlepiece.extension", value: "connectors") {
                ConnectorsView(store: connectors)
            }
        }
    }
}
#endif
