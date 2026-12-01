import AppKit

enum Theme {
    static let surface = NSColor(white: 1, alpha: 0.13)
    static let surfacePressed = NSColor(white: 1, alpha: 0.28)
    static let green = NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1)
    static let red = NSColor(srgbRed: 0.96, green: 0.27, blue: 0.27, alpha: 1)
    static let blue = NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 1)
    static let orange = NSColor(srgbRed: 1.0, green: 0.62, blue: 0.04, alpha: 1)
    static let yellow = NSColor(srgbRed: 1.0, green: 0.84, blue: 0.04, alpha: 1)
    static let height: CGFloat = 30

    static func level(_ percent: Int) -> NSColor {
        percent >= 80 ? red : (percent >= 50 ? yellow : green)
    }

    static func symbol(_ name: String, size: CGFloat = 14, weight: NSFont.Weight = .semibold) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight == .semibold ? .semibold : .regular)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    }
}

/// Rounded Touch Bar button with neutral / tinted / filled looks, used for IDE and system controls.
final class TouchButton: NSButton {
    enum Look { case neutral, tinted(NSColor), filled(NSColor) }

    var look: Look = .neutral { didSet { refresh() } }
    var isActionEnabled = true { didSet { refresh() } }
    var onTap: (() -> Void)?
    private var pressed = false { didSet { refresh() } }
    private var symbolName: String
    private let baseWidth: CGFloat
    private var widthConstraint: NSLayoutConstraint?

    init(symbol: String, width: CGFloat = 44, look: Look = .neutral) {
        symbolName = symbol
        baseWidth = width
        super.init(frame: .zero)
        self.look = look
        isBordered = false
        title = ""
        image = Theme.symbol(symbol)
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyDown
        wantsLayer = true
        layer?.cornerRadius = 8
        translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = widthAnchor.constraint(equalToConstant: width)
        widthConstraint?.isActive = true
        heightAnchor.constraint(equalToConstant: Theme.height).isActive = true
        target = self
        action = #selector(fire)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private var symbolSize: CGFloat = 14
    func setSymbol(_ name: String) { symbolName = name; image = Theme.symbol(name, size: symbolSize) }

    /// Applies the user's size and shape preferences.
    func applyStyle(size: ButtonSize, shape: ButtonShape) {
        widthConstraint?.constant = (baseWidth * size.scale).rounded()
        symbolSize = size.symbolSize
        image = Theme.symbol(symbolName, size: size.symbolSize)
        layer?.cornerRadius = shape.radius
    }

    @objc private func fire() { if isActionEnabled { onTap?() } }

    override func mouseDown(with event: NSEvent) {
        guard isActionEnabled else { return }
        pressed = true
        super.mouseDown(with: event)
        pressed = false
    }

    private func refresh() {
        let background: NSColor
        let foreground: NSColor
        switch look {
        case .neutral:
            background = Theme.surface
            foreground = .white
        case .tinted(let color):
            background = Theme.surface
            foreground = color
        case .filled(let color):
            background = color
            foreground = .white
        }
        layer?.backgroundColor = (pressed ? Theme.surfacePressed : background).cgColor
        contentTintColor = foreground
        alphaValue = isActionEnabled ? 1 : 0.35
    }
}

/// Compact read-only tile: icon, primary value, small caption and a thin level bar.
final class PillView: NSView {
    private let icon = NSImageView()
    private let value = NSTextField(labelWithString: "")
    private let caption = NSTextField(labelWithString: "")
    private let barFill = NSView()
    private var barWidth: NSLayoutConstraint?
    private var fraction: CGFloat = 0

    init(symbol: String, width: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.backgroundColor = Theme.surface.cgColor
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: width).isActive = true
        heightAnchor.constraint(equalToConstant: Theme.height).isActive = true

        icon.image = Theme.symbol(symbol, size: 13)
        icon.contentTintColor = NSColor.white.withAlphaComponent(0.7)
        icon.translatesAutoresizingMaskIntoConstraints = false

        value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        value.textColor = .white
        caption.font = .systemFont(ofSize: 8, weight: .medium)
        caption.textColor = NSColor.white.withAlphaComponent(0.55)
        for label in [value, caption] {
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
        }

        // The tile background doubles as the progress bar, so text never overlaps it.
        layer?.masksToBounds = true
        barFill.wantsLayer = true
        barFill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(barFill, positioned: .below, relativeTo: nil)

        [icon, value, caption].forEach(addSubview)
        let fillWidth = barFill.widthAnchor.constraint(equalToConstant: 0)
        barWidth = fillWidth
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            value.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 5),
            value.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            value.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            caption.leadingAnchor.constraint(equalTo: value.leadingAnchor),
            caption.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            caption.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            barFill.leadingAnchor.constraint(equalTo: leadingAnchor),
            barFill.topAnchor.constraint(equalTo: topAnchor),
            barFill.bottomAnchor.constraint(equalTo: bottomAnchor),
            fillWidth,
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    /// `percent` drives bar length and colour; pass nil to hide the bar.
    func update(value text: String, caption captionText: String, percent: Int?, tint: NSColor? = nil) {
        value.stringValue = text
        caption.stringValue = captionText
        barFill.isHidden = percent == nil
        let color = tint ?? percent.map(Theme.level) ?? .white
        value.textColor = color
        barFill.layer?.backgroundColor = color.withAlphaComponent(0.28).cgColor
        fraction = CGFloat(min(max(percent ?? 0, 0), 100)) / 100
        needsLayout = true
    }

    override func layout() {
        super.layout()
        barWidth?.constant = max(0, bounds.width * fraction)
    }
}

/// Subtle rounded container that groups related buttons.
final class GroupView: NSStackView {
    init(views: [NSView], spacing: CGFloat = 4) {
        super.init(frame: .zero)
        orientation = .horizontal
        self.spacing = spacing
        alignment = .centerY
        translatesAutoresizingMaskIntoConstraints = false
        views.forEach(addArrangedSubview)
    }

    required init?(coder: NSCoder) { fatalError() }
}
