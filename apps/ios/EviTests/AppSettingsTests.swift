import Foundation
import Testing
@testable import Evi

@Suite struct AppSettingsTests {
    private let store = TestDefaults()

    @Test func startsWithDefaults() {
        defer { store.clear() }
        let settings = store.makeSettings()

        #expect(settings.serverURL == "http://localhost:8080")
        #expect(settings.defaultModel == .qwen)
        #expect(settings.appearance == .system)
        #expect(settings.quickShortcut == .optionE)
        #expect(settings.isQuickShortcutTaken == false)
    }

    @Test func initDoesNotWriteDefaults() {
        defer { store.clear() }
        _ = store.makeSettings()

        #expect(store.defaults.persistentDomain(forName: store.name)?.isEmpty ?? true)
    }

    @Test func changesSurviveRelaunch() {
        defer { store.clear() }
        let settings = store.makeSettings()
        settings.serverURL = "http://192.168.1.5:8080"
        settings.appearance = .dark
        settings.quickShortcut = .shiftCommandE
        settings.isQuickShortcutTaken = true

        let reloaded = store.makeSettings()

        #expect(reloaded.serverURL == "http://192.168.1.5:8080")
        #expect(reloaded.appearance == .dark)
        #expect(reloaded.quickShortcut == .shiftCommandE)
        #expect(reloaded.isQuickShortcutTaken == false)
    }

    @Test func unknownStoredValuesFallBack() {
        defer { store.clear() }
        store.defaults.set("unknown-model", forKey: "defaultModel")
        store.defaults.set("sepia", forKey: "appearance")
        store.defaults.set("hyperE", forKey: "quickShortcut")

        let settings = store.makeSettings()

        #expect(settings.defaultModel == .qwen)
        #expect(settings.appearance == .system)
        #expect(settings.quickShortcut == .optionE)
    }

    @Test func unavailableStoredModelFallsBack() {
        defer { store.clear() }
        store.defaults.set(ModelChoice.claudeSonnet.rawValue, forKey: "defaultModel")

        #expect(store.makeSettings().defaultModel == .qwen)
    }

    @Test func wrongStoredTypesFallBack() {
        defer { store.clear() }
        store.defaults.set(42, forKey: "appearance")
        store.defaults.set(true, forKey: "quickShortcut")

        let settings = store.makeSettings()

        #expect(settings.appearance == .system)
        #expect(settings.quickShortcut == .optionE)
    }

    @Test(arguments: [
        "http://localhost:8080",
        "https://evi.example.com",
        "http://192.168.1.5:8080/api",
        "  http://localhost:8080  ",
        "http://localhost:8080\n",
        "HTTP://LOCALHOST",
    ])
    func acceptsHTTPAddresses(_ text: String) {
        #expect(AppSettings.validURL(text) != nil)
    }

    @Test(arguments: [
        "",
        "localhost:8080",
        "localhost",
        "ftp://localhost",
        "http://",
        "http://local host",
        "file:///tmp",
    ])
    func rejectsOtherInput(_ text: String) {
        #expect(AppSettings.validURL(text) == nil)
    }

    @Test func baseURLFallsBackWhenStoredAddressIsInvalid() {
        defer { store.clear() }
        store.defaults.set("not a url", forKey: "serverURL")

        let settings = store.makeSettings()

        #expect(settings.serverBaseURL.absoluteString == "http://localhost:8080")
    }

    @Test func baseURLUsesStoredAddress() {
        defer { store.clear() }
        let settings = store.makeSettings()
        settings.serverURL = "https://evi.example.com/api"

        #expect(settings.serverBaseURL.absoluteString == "https://evi.example.com/api")
    }
}
