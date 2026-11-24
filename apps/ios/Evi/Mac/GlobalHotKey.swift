#if os(macOS)
import Carbon.HIToolbox

// Carbon hot keys work in the sandbox without Accessibility permission, unlike NSEvent global monitors.
final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void

    // Fails only if another app holds the combination exclusively; system shortcuts like Spotlight go undetected.
    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            MainActor.assumeIsolated {
                Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue().action()
            }
            return noErr
        }, 1, &eventType, context, &handlerRef)

        let hotKeyID = EventHotKeyID(signature: OSType(0x4556_4931), id: 1)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        guard status == noErr else { return nil }
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}

extension QuickShortcut {
    var carbonKey: (keyCode: Int, modifiers: Int)? {
        switch self {
        case .optionE: (kVK_ANSI_E, optionKey)
        case .optionSpace: (kVK_Space, optionKey)
        case .shiftCommandE: (kVK_ANSI_E, shiftKey | cmdKey)
        case .off: nil
        }
    }
}
#endif
