#if os(macOS)
import Carbon.HIToolbox
import Testing
@testable import Evi

@Suite struct QuickShortcutTests {
    @Test func mapsPresetsToCarbonKeys() {
        #expect(QuickShortcut.optionE.carbonKey?.keyCode == kVK_ANSI_E)
        #expect(QuickShortcut.optionE.carbonKey?.modifiers == optionKey)
        #expect(QuickShortcut.optionSpace.carbonKey?.keyCode == kVK_Space)
        #expect(QuickShortcut.optionSpace.carbonKey?.modifiers == optionKey)
        #expect(QuickShortcut.shiftCommandE.carbonKey?.keyCode == kVK_ANSI_E)
        #expect(QuickShortcut.shiftCommandE.carbonKey?.modifiers == shiftKey | cmdKey)
    }

    @Test func offHasNoKey() {
        #expect(QuickShortcut.off.carbonKey == nil)
    }

    @Test func everyPresetIsDistinct() {
        let keys = QuickShortcut.allCases.compactMap(\.carbonKey).map { "\($0.keyCode)-\($0.modifiers)" }
        #expect(Set(keys).count == QuickShortcut.allCases.count - 1)
    }
}
#endif
