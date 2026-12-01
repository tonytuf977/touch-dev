import AppKit
import CoreAudio

enum LevelKind {
    case brightness, volume, keyboard

    var symbol: String {
        switch self {
        case .brightness: return "sun.max"
        case .volume: return "speaker.wave.2"
        case .keyboard: return "light.max"
        }
    }
}

/// Reads and writes system output volume, display brightness and keyboard backlight (0...1).
enum Levels {
    static func get(_ kind: LevelKind) -> Float {
        switch kind {
        case .volume: return volume() ?? 0
        case .brightness: return displayBrightness() ?? 0.5
        case .keyboard: return keyboardBrightness() ?? 0
        }
    }

    static func set(_ kind: LevelKind, _ value: Float) {
        let v = min(1, max(0, value))
        switch kind {
        case .volume:
            if v > 0 && isMuted() { setMuted(false) }
            setVolume(v)
        case .brightness: setDisplayBrightness(v)
        case .keyboard: queueKeyboardBrightness(v)
        }
    }

    // MARK: Volume (CoreAudio)

    private static func outputDevice() -> AudioObjectID? {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    // 'vmvc': the virtual main volume used by the system volume keys.
    private static var volumeAddress = AudioObjectPropertyAddress(mSelector: 0x766D7663,
                                                                  mScope: kAudioDevicePropertyScopeOutput,
                                                                  mElement: kAudioObjectPropertyElementMain)

    private static func volume() -> Float? {
        guard let device = outputDevice() else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &volumeAddress, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func setVolume(_ value: Float) {
        guard let device = outputDevice() else { return }
        var v = Float32(value)
        let status = AudioObjectSetPropertyData(device, &volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if status != noErr {
            NSLog("TouchDev: CoreAudio volume failed (\(status)), using AppleScript")
            NSAppleScript(source: "set volume output volume \(Int(value * 100))")?.executeAndReturnError(nil)
        }
    }

    private static var muteAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                                                mScope: kAudioDevicePropertyScopeOutput,
                                                                mElement: kAudioObjectPropertyElementMain)

    static func isMuted() -> Bool {
        guard let device = outputDevice() else { return false }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &value) == noErr && value != 0
    }

    static func setMuted(_ muted: Bool) {
        guard let device = outputDevice() else { return }
        var value: UInt32 = muted ? 1 : 0
        let status = AudioObjectSetPropertyData(device, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        if status != noErr {
            NSAppleScript(source: "set volume output muted \(muted)")?.executeAndReturnError(nil)
        }
    }

    // MARK: Display brightness (private DisplayServices)

    private static let displayServices = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static var builtinDisplay: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }

    private static func displayBrightness() -> Float? {
        guard let handle = displayServices, let sym = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        typealias Fn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        var value: Float = 0
        return unsafeBitCast(sym, to: Fn.self)(builtinDisplay, &value) == 0 ? value : nil
    }

    private static func setDisplayBrightness(_ value: Float) {
        guard let handle = displayServices, let sym = dlsym(handle, "DisplayServicesSetBrightness") else { return }
        typealias Fn = @convention(c) (CGDirectDisplayID, Float) -> Int32
        _ = unsafeBitCast(sym, to: Fn.self)(builtinDisplay, value)
    }

    // MARK: Keyboard backlight (private CoreBrightness)

    private static let keyboardClient: NSObject? = {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()

    private static func keyboardBrightness() -> Float? {
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        guard let client = keyboardClient, client.responds(to: sel), let imp = client.method(for: sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, UInt64) -> Float
        return unsafeBitCast(imp, to: Fn.self)(client, sel, 1)
    }

    private static var keyboardAutoDisabled = false
    private static let keyboardQueue = DispatchQueue(label: "touchdev.keyboard-brightness")
    private static var pendingKeyboard: Float?
    private static let pendingLock = NSLock()

    /// Slider drags fire far faster than the backlight can fade: apply only the latest value, at most ~15 times a second.
    private static func queueKeyboardBrightness(_ value: Float) {
        pendingLock.lock()
        let idle = pendingKeyboard == nil
        pendingKeyboard = value
        pendingLock.unlock()
        guard idle else { return }
        keyboardQueue.async {
            while true {
                pendingLock.lock()
                let next = pendingKeyboard
                pendingKeyboard = nil
                pendingLock.unlock()
                guard let next else { return }
                setKeyboardBrightness(next)
                Thread.sleep(forTimeInterval: 0.07)
            }
        }
    }

    private static func setKeyboardBrightness(_ value: Float) {
        let auto = NSSelectorFromString("enableAutoBrightness:forKeyboard:")
        let set = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")
        guard let client = keyboardClient, let autoImp = client.method(for: auto), let setImp = client.method(for: set) else { return }
        // Ambient auto-brightness overrides manual values, so turn it off while the user sets a level.
        typealias AutoFn = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Void
        typealias SetFn = @convention(c) (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool
        if !keyboardAutoDisabled {
            unsafeBitCast(autoImp, to: AutoFn.self)(client, auto, false, 1)
            keyboardAutoDisabled = true
        }
        _ = unsafeBitCast(setImp, to: SetFn.self)(client, set, value, 0, true, 1)
    }
}
