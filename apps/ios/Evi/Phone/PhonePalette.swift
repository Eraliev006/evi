#if os(iOS)
import SwiftUI

// The phone shell's colours in one place: a white screen, a drawer one step darker, a light fill for pills and buttons.
extension Color {
    static let phoneScreen = Color(.systemBackground)
    static let phoneDrawer = Color(.secondarySystemBackground)
    static let phoneCard = Color(.secondarySystemGroupedBackground)
    static let phoneFill = Color.primary.opacity(0.07)
}

// A plain rounded wordmark instead of an icon: nothing to confuse with another app's logo.
struct EviWordmark: View {
    var body: some View {
        Text("Evi").font(.system(.title, design: .rounded, weight: .heavy))
    }
}
#endif
