#if os(iOS)
import SwiftUI
import Observation

@Observable
final class PhoneUIState {
    var isDrawerOpen = false
    // While the chat search is open the drawer takes the whole screen width.
    var isSearching = false
    init() {
        #if DEBUG
        // Launch with `-EviDrawer YES` to start with the drawer open: screenshots, layout checks.
        isDrawerOpen = UserDefaults.standard.bool(forKey: "EviDrawer")
        isSearching = UserDefaults.standard.bool(forKey: "EviSearch")
        if isSearching { isDrawerOpen = true }
        #endif
    }
}
#endif
