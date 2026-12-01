import AppKit
import Combine

private extension NSTouchBarItem.Identifier {
    static let main = NSTouchBarItem.Identifier("dev.touchdev.main")
}

final class TouchBarController: NSObject, NSTouchBarDelegate {
    private static let barWidth: CGFloat = 1000
    private static let gap: CGFloat = 6

    private struct Piece {
        let id: String
        let view: NSView
        let width: CGFloat
    }

    private let bar = NSTouchBar()
    private let root = NSStackView()
    private let stats = SystemStats()
    private let vscode = VSCodeBridge()
    private let settings = AppSettings.shared
    private var cancellables = Set<AnyCancellable>()
    private var lastStats = Date.distantPast
    private var lastClaude = Date.distantPast

    // Persistent widgets
    private let session5h = PillView(symbol: "sparkles", width: 112)
    private let weekly7d = PillView(symbol: "calendar", width: 112)
    private let cpuPill = PillView(symbol: "cpu", width: 70)
    private let ramPill = PillView(symbol: "memorychip", width: 110)
    private let batteryPill = PillView(symbol: "battery.100", width: 78)
    private let trash = TouchButton(symbol: "trash", width: 42, look: .tinted(Theme.red))
    private lazy var controls: [String: TouchButton] = [
        "brightness": slider("sun.max", .brightness),
        "volume": slider("speaker.wave.2", .volume),
        "kbBrightness": slider("light.max", .keyboard),
        "mute": muteButton(),
        "play": media("playpause", .playPause),
    ]

    private var ide: IDEKind?
    private var idePID: pid_t = 0
    private var runState = RunState()
    private var finderSelection = 0
    private var frontmostID: String?
    private var claudeUsage: ClaudeUsage?
    private var presented = false
    private var textEditingTicks = 0
    private var lastLayoutKey = ""
    private var lastMuteCheck = Date.distantPast
    private var keyMonitor: Any?
    private var typedBuffer = ""
    private var holdUntil = Date.distantPast
    private var lastPrompt = false
    private var promptMode = false
    private var suggestions: [String] = []
    private var suggestionPrefix = ""
    private var activeSlider: LevelKind?
    private let sliderKinds: [String: LevelKind] = ["brightness": .brightness, "volume": .volume, "kbBrightness": .keyboard]
    private var sliderOpenedAt = Date()

    #if TOUCHDEV_SCREENSHOT
    func screenshotView(ideState: RunState?, slider: LevelKind?) -> NSView {
        root.orientation = .horizontal
        root.spacing = Self.gap
        root.alignment = .centerY
        root.distribution = .fill
        root.frame = NSRect(x: 0, y: 0, width: Self.barWidth, height: Theme.height)
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.black.cgColor

        ide = ideState == nil ? nil : .vscode
        runState = ideState ?? RunState()
        activeSlider = slider
        session5h.update(value: "32%", caption: "Sessione 5h", percent: 32)
        weekly7d.update(value: "58%", caption: "Settimana", percent: 58)
        cpuPill.update(value: "24%", caption: "CPU", percent: 24)
        ramPill.update(value: "8/16G", caption: "RAM · libera 8G", percent: 50)
        batteryPill.update(value: "76%", caption: "Batteria", percent: 76)
        rebuild()
        return root
    }
    #endif

    func start() {
        bar.delegate = self
        bar.defaultItemIdentifiers = [.main]

        root.orientation = .horizontal
        root.spacing = Self.gap
        root.alignment = .centerY
        root.distribution = .fill
        root.translatesAutoresizingMaskIntoConstraints = false
        root.widthAnchor.constraint(equalToConstant: Self.barWidth).isActive = true
        root.heightAnchor.constraint(equalToConstant: Theme.height).isActive = true

        trash.onTap = { FinderActions.trashSelection() }

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        applyFrontmost(NSWorkspace.shared.frontmostApplication)
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.trackTyping(event)
        }

        updateStats()
        refreshMute()
        rebuild()
        renderClaude()
        every(0.5) { [weak self] in self?.tick() }
        every(0.25) { [weak self] in if self?.promptMode == true { self?.updatePresence() } }

        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.lastLayoutKey = ""
                self?.rebuild()
                self?.updatePresence()
            }
            .store(in: &cancellables)
    }

    private func every(_ seconds: TimeInterval, _ block: @escaping () -> Void) {
        let timer = Timer(timeInterval: seconds, repeats: true) { _ in block() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard identifier == .main else { return nil }
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = root
        return item
    }

    // MARK: Polling

    private func tick() {
        var changed = false
        let now = Date()
        if now.timeIntervalSince(lastStats) >= settings.statsInterval { lastStats = now; updateStats() }
        if now.timeIntervalSince(lastClaude) >= settings.claudeIntervalMinutes * 60 { lastClaude = now; refreshClaude() }
        renderClaude()
        if now.timeIntervalSince(lastMuteCheck) >= 1 { lastMuteCheck = now; refreshMute() }

        if ide == .vscode {
            if let state = vscode.readState(), state != runState { runState = state; changed = true }
        } else if ide == .intellij {
            let pid = idePID
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let state = JetBrainsMonitor.sample(ideProcess: pid)
                DispatchQueue.main.async {
                    guard let self, self.ide == .intellij, state != self.runState else { return }
                    self.runState = state
                    self.rebuild()
                }
            }
        }

        if frontmostID == "com.apple.finder" {
            let count = FinderActions.selectionCount()
            if count != finderSelection { finderSelection = count; changed = true }
        } else if finderSelection != 0 {
            finderSelection = 0
            changed = true
        }

        if activeSlider != nil, now.timeIntervalSince(sliderOpenedAt) > 4 { closeSlider() }
        else if changed { rebuild() }
        updatePresence()
    }

    /// Hands the Touch Bar back to macOS (QuickType suggestions, emoji) while the user types in a text field.
    private func updatePresence() {
        // Typing is detected from recent key presses (no permission needed) plus the AX focused field.
        let typing = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 4
        // Video players and fullscreen video expose their own scrubber on the Touch Bar.
        let video = settings.releaseOnTyping && FocusMonitor.isPlayingVideoContext(bundleID: frontmostID)
        var editing = false
        var prompt = false
        if settings.releaseOnTyping {
            if ide == nil {
                editing = typing || FocusMonitor.isEditingText()
            } else if settings.suggestionsInIDE && (FocusMonitor.isEditingPrompt(pid: idePID)
                        || (ide == .intellij && recentlyTyped(6) && FocusMonitor.isWebContentFocused(pid: idePID))) {
                // JetBrains text fields don't feed macOS QuickType, so TouchDev shows its own suggestions.
                editing = true
            }
        }
        // AX focus briefly disappears while typing in embedded web views; hold the state for a moment.
        if ide != nil {
            if prompt || editing { holdUntil = Date().addingTimeInterval(1.5); lastPrompt = prompt }
            else if Date() < holdUntil { prompt = lastPrompt; editing = !lastPrompt }
        }
        FocusMonitor.debug("presence front=\(frontmostID ?? "-") ide=\(String(describing: ide)) prompt=\(prompt) editing=\(editing) typed=\(typing) mode=\(promptMode)")
        if prompt != promptMode { promptMode = prompt; suggestions = []; lastLayoutKey = ""; rebuild() }
        if promptMode { refreshSuggestions() }
        textEditingTicks = editing ? min(textEditingTicks + 1, 3) : 0
        let wanted = settings.touchBarVisible && textEditingTicks < 1 && !video
                guard wanted != presented else { return }
        presented = wanted
        wanted ? SystemTouchBar.present(bar) : SystemTouchBar.dismiss(bar)
    }

    // MARK: Word suggestions for IDE prompts

    /// Keeps the word being typed, for fields whose text macOS cannot read (embedded web views).
    private func trackTyping(_ event: NSEvent) {
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) { typedBuffer = ""; return }
        if event.keyCode == 51 { typedBuffer = String(typedBuffer.dropLast()); return }
        if let ch = event.characters, ch.count == 1, ch.first!.isLetter || ch == "'" { typedBuffer += ch } else { typedBuffer = "" }
    }

    private func recentlyTyped(_ seconds: Double) -> Bool {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < seconds
    }

    private func refreshSuggestions() {
        var words: [String] = []
        var prefix = ""
        do {
            let before = FocusMonitor.textBeforeCaret(pid: idePID) ?? typedBuffer
            prefix = String(before.reversed().prefix { $0.isLetter || $0 == "'" }.reversed())
            if prefix.count >= 1 {
                let checker = NSSpellChecker.shared
                let range = NSRange(location: 0, length: (prefix as NSString).length)
                for lang in ["it", "en"] {
                    for w in checker.completions(forPartialWordRange: range, in: prefix, language: lang,
                                                 inSpellDocumentWithTag: 0) ?? [] where !words.contains(w) {
                        words.append(w)
                    }
                }
            }
        }
        let top = Array(words.prefix(3))
        guard top != suggestions || prefix != suggestionPrefix else { return }
        suggestions = top
        suggestionPrefix = prefix
        lastLayoutKey = ""
        rebuild()
    }

    private func showSuggestions() {
        root.arrangedSubviews.forEach { root.removeArrangedSubview($0); $0.removeFromSuperview() }
        let left = NSView(), right = NSView()
        [left, right].forEach { $0.setContentHuggingPriority(.init(1), for: .horizontal) }
        root.addArrangedSubview(left)
        for i in 0..<3 {
            let word = i < suggestions.count ? suggestions[i] : ""
            let button = TouchButton(symbol: "textformat", width: 200)
            button.imagePosition = .noImage
            button.attributedTitle = NSAttributedString(string: word, attributes: [
                .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 15)])
            button.isActionEnabled = !word.isEmpty
            button.onTap = { [weak self] in
                guard let self else { return }
                KeySender.type(String(word.dropFirst(self.suggestionPrefix.count)) + " ")
                self.typedBuffer = ""
                self.suggestions = []
                self.lastLayoutKey = ""
                self.rebuild()
            }
            button.applyStyle(size: settings.buttonSize, shape: settings.buttonShape)
            root.addArrangedSubview(button)
        }
        root.addArrangedSubview(right)
    }

    // MARK: Frontmost app

    @objc private func frontAppChanged(_ note: Notification) {
        applyFrontmost(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
    }

    private func applyFrontmost(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        frontmostID = app.bundleIdentifier
        let kind = IDEKind.detect(bundleID: app.bundleIdentifier)
        if kind != ide {
            ide = kind
            runState = RunState()
        }
        idePID = app.processIdentifier
        textEditingTicks = 0
        rebuild()
    }

    // MARK: Layout

    private func media(_ symbol: String, _ key: KeySender.Media) -> TouchButton {
        let button = TouchButton(symbol: symbol, width: 34)
        button.onTap = { KeySender.press(key) }
        return button
    }

    private func muteButton() -> TouchButton {
        let button = TouchButton(symbol: "speaker.fill", width: 34)
        button.onTap = { [weak self, weak button] in
            Levels.setMuted(!Levels.isMuted())
            self?.refreshMute()
            _ = button
        }
        return button
    }

    private func refreshMute() {
        let muted = Levels.isMuted()
        guard let button = controls["mute"] else { return }
        button.setSymbol(muted ? "speaker.slash.fill" : "speaker.fill")
        button.look = muted ? .filled(Theme.red) : .neutral
    }

    private func slider(_ symbol: String, _ kind: LevelKind) -> TouchButton {
        let button = TouchButton(symbol: symbol, width: 34)
        button.onTap = { [weak self] in self?.openSlider(kind) }
        return button
    }

    private func openSlider(_ kind: LevelKind) {
        activeSlider = kind
        sliderOpenedAt = Date()
        lastLayoutKey = ""
        rebuild()
    }

    private func closeSlider() {
        activeSlider = nil
        lastLayoutKey = ""
        rebuild()
    }

    @objc private func sliderMoved(_ sender: NSSlider) {
        guard let kind = activeSlider else { return }
        sliderOpenedAt = Date()
        Levels.set(kind, Float(sender.doubleValue))
    }

    /// Compact level control (icon + slider) that replaces the tapped button in place, like the system control strip.
    private func sliderPiece(_ kind: LevelKind) -> Piece {
        let icon = TouchButton(symbol: kind.symbol, width: 34, look: .filled(Theme.blue))
        icon.applyStyle(size: settings.buttonSize, shape: settings.buttonShape)
        icon.onTap = { [weak self] in self?.closeSlider() }

        #if TOUCHDEV_SCREENSHOT
        let levelValue = 0.6
        #else
        let levelValue = Double(Levels.get(kind))
        #endif
        let level = NSSlider(value: levelValue, minValue: 0, maxValue: 1,
                             target: self, action: #selector(sliderMoved(_:)))
        level.isContinuous = true
        level.trackFillColor = Theme.blue
        level.translatesAutoresizingMaskIntoConstraints = false
        level.widthAnchor.constraint(equalToConstant: 190).isActive = true

        let width = (34 * settings.buttonSize.scale).rounded() + 190 + 4
        return Piece(id: "slider-\(kind)", view: GroupView(views: [icon, level], spacing: 4), width: width)
    }

    private func rebuild() {
        if promptMode {
            let key = "prompt|" + suggestions.joined(separator: ",")
            guard key != lastLayoutKey else { return }
            lastLayoutKey = key
            showSuggestions()
            return
        }
        var pieces = orderedPieces()

        // Drop the least important widgets until everything fits the Touch Bar.
        func total(_ list: [Piece]) -> CGFloat {
            list.reduce(0) { $0 + $1.width } + CGFloat(list.count) * Self.gap + 12
        }
        for id in ["mute", "7d", "kbBrightness", "brightness"] where total(pieces) > Self.barWidth {
            pieces.removeAll { $0.id == id }
        }

        let key = pieces.map(\.id).joined(separator: ",") + "|\(runState)|\(finderSelection)"
        guard key != lastLayoutKey else { return }
        lastLayoutKey = key

        root.arrangedSubviews.forEach { root.removeArrangedSubview($0); $0.removeFromSuperview() }
        for piece in pieces { root.addArrangedSubview(piece.view) }
    }

    private func orderedPieces() -> [Piece] {
        var pieces: [Piece] = []
        let size = settings.buttonSize, shape = settings.buttonShape
        let bw = { (w: CGFloat) in (w * size.scale).rounded() }
        if ide != nil && settings.showIDEControls {
            let buttons = ideButtons()
            buttons.forEach { $0.applyStyle(size: size, shape: shape) }
            pieces.append(Piece(id: "ide", view: GroupView(views: buttons, spacing: 4),
                                width: CGFloat(buttons.count) * bw(40) + CGFloat(buttons.count - 1) * 4))
        }
        trash.isActionEnabled = finderSelection > 0
        trash.applyStyle(size: size, shape: shape)
        controls.values.forEach { $0.applyStyle(size: size, shape: shape) }
        for item in settings.items where item.enabled {
            switch item.id {
            case "5h": pieces.append(Piece(id: "5h", view: session5h, width: 112))
            case "7d": pieces.append(Piece(id: "7d", view: weekly7d, width: 112))
            case "cpu": pieces.append(Piece(id: "cpu", view: cpuPill, width: 70))
            case "ram": pieces.append(Piece(id: "ram", view: ramPill, width: 110))
            case "battery": pieces.append(Piece(id: "battery", view: batteryPill, width: 78))
            case "trash": pieces.append(Piece(id: "trash", view: trash, width: bw(42)))
            case "spacer":
                let spacer = NSView()
                spacer.setContentHuggingPriority(.init(1), for: .horizontal)
                spacer.translatesAutoresizingMaskIntoConstraints = false
                pieces.append(Piece(id: "spacer", view: spacer, width: 0))
            default:
                if let kind = sliderKinds[item.id], kind == activeSlider {
                    pieces.append(sliderPiece(kind))
                } else if let button = controls[item.id] { pieces.append(Piece(id: item.id, view: button, width: bw(34))) }
            }
        }
        return pieces
    }

    // MARK: IDE controls (mirrors the VS Code debug toolbar)

    private func ideButtons() -> [TouchButton] {
        guard let kind = ide else { return [] }

        func button(_ symbol: String, _ look: TouchButton.Look, _ action: IDEAction,
                    enabled: Bool = true, optimistic: RunState? = nil) -> TouchButton {
            let b = TouchButton(symbol: symbol, width: 40, look: look)
            b.isActionEnabled = enabled
            b.onTap = { [weak self] in
                guard let self else { return }
                kind.perform(action, bridge: self.vscode)
                if let optimistic, kind == .vscode, !self.vscode.isAlive {
                    self.runState = optimistic
                    self.rebuild()
                }
            }
            return b
        }

        switch (runState.running, runState.debugging) {
        case (false, _):
            return [
                button("play.fill", .filled(Theme.green), .run, optimistic: RunState(running: true)),
                button("ladybug.fill", .tinted(Theme.orange), .debug,
                       optimistic: RunState(running: true, debugging: true)),
            ]
        case (true, true):
            let resume = runState.paused
            return [
                button(resume ? "play.fill" : "pause.fill", resume ? .filled(Theme.green) : .neutral,
                       resume ? .resume : .pause),
                button("arrow.uturn.right", .neutral, .stepOver, enabled: resume),
                button("arrow.down.to.line", .neutral, .stepInto, enabled: resume),
                button("arrow.up.to.line", .neutral, .stepOut, enabled: resume),
                button("arrow.clockwise", .tinted(Theme.green), .restart),
                button("stop.fill", .filled(Theme.red), .stop, optimistic: RunState()),
            ]
        case (true, false):
            let running = button("play.fill", .filled(Theme.green), .run, enabled: false)
            return [
                running,
                button("arrow.clockwise", .tinted(Theme.green), .restart),
                button("stop.fill", .filled(Theme.red), .stop, optimistic: RunState()),
            ]
        }
    }

    // MARK: Data

    private func updateStats() {
        let s = stats.sample()
        let gb = { (b: UInt64) in String(format: "%.0f", Double(b) / 1_073_741_824) }
        let ramPercent = s.ramTotalBytes == 0 ? 0 : Int(Double(s.ramUsedBytes) / Double(s.ramTotalBytes) * 100)

        cpuPill.update(value: String(format: "%.0f%%", s.cpuPercent), caption: "CPU", percent: Int(s.cpuPercent))
        ramPill.update(value: "\(gb(s.ramUsedBytes))/\(gb(s.ramTotalBytes))G",
                       caption: "RAM · libera \(gb(s.ramFreeBytes))G", percent: ramPercent)

        if let pct = s.batteryPercent {
            let tint: NSColor = s.isCharging ? Theme.green : (pct <= 20 ? Theme.red : (pct <= 40 ? Theme.yellow : .white))
            batteryPill.update(value: "\(pct)%", caption: s.isCharging ? "In carica" : "Batteria", percent: pct, tint: tint)
        } else {
            batteryPill.update(value: "AC", caption: "Alimentatore", percent: nil)
        }
    }

    private func refreshClaude() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let usage = ClaudeUsageProvider.fetch()
            DispatchQueue.main.async {
                if let usage { self?.claudeUsage = usage }
                self?.renderClaude()
            }
        }
    }

    private func renderClaude() {
        func render(_ pill: PillView, _ title: String, _ pct: Int?, _ reset: Date?) {
            guard let pct else { pill.update(value: "—", caption: title, percent: nil); return }
            var caption = title
            if let reset, reset > Date() { caption += " · ↻ \(Self.remaining(until: reset))" }
            pill.update(value: "\(pct)%", caption: caption, percent: pct)
        }
        render(session5h, "Sessione 5h", claudeUsage?.sessionPercent, claudeUsage?.sessionResetsAt)
        render(weekly7d, "Settimana", claudeUsage?.weeklyPercent, claudeUsage?.weeklyResetsAt)
    }

    private static func remaining(until date: Date) -> String {
        let minutes = max(0, Int(date.timeIntervalSinceNow / 60))
        if minutes >= 1440 { return "\(minutes / 1440)g \((minutes % 1440) / 60)h" }
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

/// Private DFRFoundation entry points used to show a Touch Bar at system level.
enum SystemTouchBar {
    private typealias PresentFn = @convention(c) (AnyObject, Selector, NSTouchBar, Int, NSString?) -> Void
    private typealias DismissFn = @convention(c) (AnyObject, Selector, NSTouchBar) -> Void

    static func present(_ bar: NSTouchBar) {
        if let handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY),
           let sym = dlsym(handle, "DFRSystemModalShowsCloseBoxWhenFrontMost") {
            typealias Fn = @convention(c) (Bool) -> Void
            unsafeBitCast(sym, to: Fn.self)(false)
        }
        let selector = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        let cls: AnyObject = NSTouchBar.self
        guard cls.responds(to: selector), let imp = cls.method(for: selector) else {
            NSLog("TouchDev: private Touch Bar API unavailable on this macOS version")
            return
        }
        unsafeBitCast(imp, to: PresentFn.self)(cls, selector, bar, 1, nil)
    }

    static func dismiss(_ bar: NSTouchBar) {
        let selector = NSSelectorFromString("dismissSystemModalTouchBar:")
        let cls: AnyObject = NSTouchBar.self
        guard cls.responds(to: selector), let imp = cls.method(for: selector) else { return }
        unsafeBitCast(imp, to: DismissFn.self)(cls, selector, bar)
    }
}
