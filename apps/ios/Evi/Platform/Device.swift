#if os(iOS)
import UIKit

enum Device {
    // The phone gets its own shell (drawer + bottom composer); an iPad keeps the split view.
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    static func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
#endif
