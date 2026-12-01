import AppKit

enum IDEAction: String {
    case run, debug, stop, restart, resume, pause, stepOver, stepInto, stepOut
}

struct RunState: Equatable {
    var running = false
    var debugging = false
    var paused = false
}

enum IDEKind {
    case vscode, intellij

    static func detect(bundleID: String?) -> IDEKind? {
        guard let id = bundleID else { return nil }
        if id.hasPrefix("com.microsoft.VSCode") || id == "com.vscodium" { return .vscode }
        if id.hasPrefix("com.jetbrains.") { return .intellij }
        return nil
    }

    /// Executes through the VS Code extension when it is alive, otherwise falls back to the default keybindings.
    func perform(_ action: IDEAction, bridge: VSCodeBridge) {
        if self == .vscode, bridge.send(action) { return }
        switch self {
        case .vscode: vscodeKeys(action)
        case .intellij: intellijKeys(action)
        }
    }

    private func vscodeKeys(_ action: IDEAction) {
        switch action {
        case .run: KeySender.shortcut(keyCode: KeyCode.f5, flags: .maskControl)
        case .debug, .resume: KeySender.shortcut(keyCode: KeyCode.f5)
        case .stop: KeySender.shortcut(keyCode: KeyCode.f5, flags: .maskShift)
        case .restart: KeySender.shortcut(keyCode: KeyCode.f5, flags: [.maskCommand, .maskShift])
        case .pause: KeySender.shortcut(keyCode: KeyCode.f6)
        case .stepOver: KeySender.shortcut(keyCode: KeyCode.f10)
        case .stepInto: KeySender.shortcut(keyCode: KeyCode.f11)
        case .stepOut: KeySender.shortcut(keyCode: KeyCode.f11, flags: .maskShift)
        }
    }

    private func intellijKeys(_ action: IDEAction) {
        switch action {
        case .run: KeySender.shortcut(keyCode: KeyCode.r, flags: .maskControl)
        case .debug: KeySender.shortcut(keyCode: KeyCode.d, flags: .maskControl)
        case .stop: KeySender.shortcut(keyCode: KeyCode.f2, flags: .maskCommand)
        case .restart: KeySender.shortcut(keyCode: KeyCode.r, flags: [.maskControl, .maskCommand])
        case .resume: KeySender.shortcut(keyCode: KeyCode.f9, flags: .maskAlternate)
        case .pause: break
        case .stepOver: KeySender.shortcut(keyCode: KeyCode.f8)
        case .stepInto: KeySender.shortcut(keyCode: KeyCode.f7)
        case .stepOut: KeySender.shortcut(keyCode: KeyCode.f8, flags: .maskShift)
        }
    }
}
