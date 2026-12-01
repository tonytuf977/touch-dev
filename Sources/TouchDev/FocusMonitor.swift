import AppKit
import ApplicationServices

enum FocusMonitor {
    private static let textRoles: Set<String> = [
        kAXTextFieldRole as String, kAXTextAreaRole as String, kAXComboBoxRole as String, "AXSearchField",
    ]

    /// Inside an IDE: true when a text field other than the code editor has focus (chat/prompt, search box...).
    static func isEditingPrompt(pid: pid_t) -> Bool {
        guard AXIsProcessTrusted() else { debug("AX not trusted"); return false }
        let app = AXUIElementCreateApplication(pid)
        if !enabledPIDs.contains(pid) {
            // Electron apps (VS Code) only expose their accessibility tree on request.
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            enabledPIDs.insert(pid)
        }
        var focused: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused)
        guard result == .success, let element = focused else { debug("no focused element (\(result.rawValue))"); return false }
        let ax = element as! AXUIElement

        func text(_ attribute: String) -> String {
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(ax, attribute as CFString, &value)
            return (value as? String) ?? ""
        }
        let role = text(kAXRoleAttribute as String), subrole = text(kAXSubroleAttribute as String)
        debug("role=\(role) subrole=\(subrole) desc=\(text("AXDescription")) title=\(text("AXTitle")) help=\(text("AXHelp")) dom=\(text("AXDOMClassList")) id=\(text("AXDOMIdentifier"))")
        guard textRoles.contains(role) || textRoles.contains(subrole) else { return false }
        let label = [text(kAXDescriptionAttribute as String), text(kAXTitleAttribute as String),
                     text(kAXHelpAttribute as String)].joined(separator: " ").lowercased()
        if label.contains("terminal") { return false }
        return !label.contains("editor")
    }

    /// True when the focused element of `pid` is embedded web content (e.g. JCEF panels in JetBrains IDEs).
    /// True when the focused element is a web view or one the IDE doesn't expose to Accessibility.
    static func isWebContentFocused(pid: pid_t) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute as CFString,
                                            &focused) == .success, let element = focused else { return true }
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element as! AXUIElement, kAXRoleAttribute as CFString, &role)
        let r = (role as? String) ?? ""
        return r.isEmpty || r == "AXWebArea" || r == "JavaAxIgnore"
    }

    /// Text before the caret in the focused field of `pid`, or nil when it cannot be read.
    static func textBeforeCaret(pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else { return nil }
        let ax = element as! AXUIElement
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXValueAttribute as CFString, &value) == .success,
              let text = value as? String else { debug("no AXValue"); return nil }
        var range: CFTypeRef?
        var caret = (text as NSString).length
        if AXUIElementCopyAttributeValue(ax, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
           let raw = range, CFGetTypeID(raw) == AXValueGetTypeID() {
            var cf = CFRange()
            if AXValueGetValue(raw as! AXValue, .cfRange, &cf) { caret = min(cf.location, caret) }
        }
        return (text as NSString).substring(to: caret)
    }

    private static var lastDebug = ""
    /// Writes focus diagnostics (only when `defaults write dev.touchdev.app debugFocus -bool true`) to ~/.touchdev/ax-debug.log.
    static func debug(_ line: String) {
        guard UserDefaults.standard.bool(forKey: "debugFocus"), line != lastDebug else { return }
        lastDebug = line
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".touchdev/ax-debug.log")
        let entry = "\(Date()) \(line)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(Data(entry.utf8)); try? handle.close()
        } else {
            try? entry.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private static var enabledPIDs = Set<pid_t>()

    /// True when the focused UI element of the frontmost app accepts text (so macOS should show its own QuickType bar).
    static func isEditingText() -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else { return false }
        let axElement = element as! AXUIElement

        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(axElement, kAXRoleAttribute as CFString, &role)
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(axElement, kAXSubroleAttribute as CFString, &subrole)
        return textRoles.contains((role as? String) ?? "") || textRoles.contains((subrole as? String) ?? "")
    }
}

extension FocusMonitor {
    private static let players: Set<String> = [
        "com.apple.QuickTimePlayerX", "org.videolan.vlc", "com.colliderli.iina", "com.apple.TV",
        "io.mpv", "com.plexapp.plexmediaplayer", "com.firecore.infuse", "com.apple.Photos",
    ]
    private static let browsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "com.brave.Browser",
    ]

    /// True for dedicated video players, or a browser window in fullscreen (video playback).
    static func isPlayingVideoContext(bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        if players.contains(id) { return true }
        guard browsers.contains(id), AXIsProcessTrusted(),
              let app = NSWorkspace.shared.frontmostApplication else { return false }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let win = window else { return false }
        var full: CFTypeRef?
        AXUIElementCopyAttributeValue(win as! AXUIElement, "AXFullScreen" as CFString, &full)
        return (full as? Bool) == true
    }
}

enum FinderActions {
    /// Number of items currently selected in Finder (or on the Desktop).
    static func selectionCount() -> Int {
        let script = NSAppleScript(source: "tell application \"Finder\" to count of (get selection)")
        var error: NSDictionary?
        let result = script?.executeAndReturnError(&error)
        return error == nil ? Int(result?.int32Value ?? 0) : 0
    }

    /// Moves the selection to the Trash, same as "Move to Trash" in the context menu.
    static func trashSelection() {
        let script = NSAppleScript(source: "tell application \"Finder\" to delete (get selection)")
        var error: NSDictionary?
        script?.executeAndReturnError(&error)
    }
}
