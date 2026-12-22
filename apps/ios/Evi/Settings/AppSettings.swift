import Foundation
import Observation

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum QuickShortcut: String, CaseIterable, Identifiable {
    case optionE, optionSpace, shiftCommandE, off

    var id: Self { self }

    var label: String {
        switch self {
        case .optionE: "⌥E"
        case .optionSpace: "⌥Space"
        case .shiftCommandE: "⇧⌘E"
        case .off: "Off"
        }
    }
}

@Observable
final class AppSettings {
    static let defaultServerURL = "http://localhost:8080"

    var serverURL: String {
        didSet { defaults.set(serverURL, forKey: Key.serverURL); if Self.endpoint(oldValue) != Self.endpoint(serverURL) { authSession?.connectionChanged() } }
    }
    var authURL: String {
        didSet { defaults.set(authURL, forKey: "authURL"); if Self.endpoint(oldValue) != Self.endpoint(authURL) { authSession?.connectionChanged() } }
    }
    var authSession: AuthSession?
    // nil follows whatever the server calls its default.
    var defaultModel: String? {
        didSet { defaults.set(defaultModel, forKey: Key.defaultModel) }
    }
    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }
    var quickShortcut: QuickShortcut {
        didSet { defaults.set(quickShortcut.rawValue, forKey: Key.quickShortcut) }
    }
    var showsNotchActivity: Bool {
        didSet { defaults.set(showsNotchActivity, forKey: Key.showsNotchActivity) }
    }

    // Runtime state, not saved: set when another app already owns the shortcut.
    var isQuickShortcutTaken = false

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        serverURL = defaults.string(forKey: Key.serverURL) ?? Self.defaultServerURL
        authURL = defaults.string(forKey: "authURL") ?? "http://localhost:8081"
        defaultModel = defaults.string(forKey: Key.defaultModel)
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init) ?? .system
        quickShortcut = defaults.string(forKey: Key.quickShortcut).flatMap(QuickShortcut.init) ?? .optionE
        showsNotchActivity = defaults.object(forKey: Key.showsNotchActivity) as? Bool ?? true
    }

    var serverBaseURL: URL {
        Self.validURL(serverURL) ?? URL(string: Self.defaultServerURL)!
    }

    static func validURL(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host() != nil else { return nil }
        return url
    }

    static func endpoint(_ text: String) -> URL? {
        guard let url = validURL(text), url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { return nil }
        var value = url.absoluteString
        while value.hasSuffix("/") { value.removeLast() }
        return URL(string: value)
    }

    private enum Key {
        static let serverURL = "serverURL"
        static let defaultModel = "defaultModel"
        static let appearance = "appearance"
        static let quickShortcut = "quickShortcut"
        static let showsNotchActivity = "showsNotchActivity"
    }
}
