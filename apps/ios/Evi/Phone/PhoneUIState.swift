#if os(iOS)
import SwiftUI
import Observation

// What the phone shell shares with its screens: the drawer and a short notice for features that aren't built yet.
@Observable
final class PhoneUIState {
    var isDrawerOpen = false
    // While the chat search is open the drawer takes the whole screen width.
    var isSearching = false
    private(set) var notice: String?
    @ObservationIgnored private var hideNotice: Task<Void, Never>?

    init() {
        #if DEBUG
        // Launch with `-EviDrawer YES` to start with the drawer open: screenshots, layout checks.
        isDrawerOpen = UserDefaults.standard.bool(forKey: "EviDrawer")
        isSearching = UserDefaults.standard.bool(forKey: "EviSearch")
        if isSearching { isDrawerOpen = true }
        #endif
    }

    func notify(_ text: String) {
        hideNotice?.cancel()
        notice = text
        AccessibilityNotification.Announcement(text).post()
        hideNotice = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { notice = nil }
        }
    }
}
#endif
