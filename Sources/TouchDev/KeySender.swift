import AppKit
import ApplicationServices

enum KeySender {
    // Hardware media keys (NX_KEYTYPE_*)
    enum Media: Int32 {
        case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7, playPause = 16
    }

    static func press(_ key: Media) {
        post(key, down: true)
        post(key, down: false)
    }

    private static func post(_ key: Media, down: Bool) {
        let flags: Int = down ? 0xA00 : 0xB00
        let data1 = Int(key.rawValue << 16) | flags
        let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                       modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flags)),
                                       timestamp: 0, windowNumber: 0, context: nil,
                                       subtype: 8, data1: data1, data2: -1)
        event?.cgEvent?.post(tap: .cghidEventTap)
    }

    /// Sends a keyboard shortcut to the frontmost app (needs the Accessibility permission).
    static func shortcut(keyCode: CGKeyCode, flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Types text into the frontmost app as if entered on the keyboard.
    static func type(_ text: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        let units = Array(text.utf16)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
            event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event?.post(tap: .cghidEventTap)
        }
    }

    static func ensureAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

enum KeyCode {
    static let r: CGKeyCode = 15
    static let d: CGKeyCode = 2
    static let f2: CGKeyCode = 120
    static let f5: CGKeyCode = 96
    static let f6: CGKeyCode = 97
    static let f7: CGKeyCode = 98
    static let f8: CGKeyCode = 100
    static let f9: CGKeyCode = 101
    static let f10: CGKeyCode = 109
    static let f11: CGKeyCode = 103
}
