import Foundation
@testable import Evi

struct TestDefaults {
    let name = "EviTests.\(UUID().uuidString)"

    var defaults: UserDefaults {
        UserDefaults(suiteName: name) ?? .standard
    }

    func makeSettings() -> AppSettings {
        AppSettings(defaults: defaults)
    }

    func clear() {
        defaults.removePersistentDomain(forName: name)
    }
}
