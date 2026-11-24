import Testing
@testable import Evi

@Suite struct NotchSettingsTests {
    private let store = TestDefaults()

    @Test func showsNotchActivityByDefault() {
        defer { store.clear() }

        #expect(store.makeSettings().showsNotchActivity)
    }

    @Test func turningItOffSurvivesRelaunch() {
        defer { store.clear() }
        store.makeSettings().showsNotchActivity = false

        #expect(store.makeSettings().showsNotchActivity == false)
    }

    @Test func nonBoolStoredValueFallsBackToOn() {
        defer { store.clear() }
        store.defaults.set("nope", forKey: "showsNotchActivity")

        #expect(store.makeSettings().showsNotchActivity)
    }
}
