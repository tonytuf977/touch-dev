import SwiftUI
import ServiceManagement

struct WidgetItem: Codable, Identifiable, Equatable {
    var id: String
    var enabled: Bool
}

enum WidgetCatalog {
    struct Info { let id: String; let title: String; let symbol: String }

    static let all: [Info] = [
        Info(id: "5h", title: "Claude · sessione 5h", symbol: "sparkles"),
        Info(id: "7d", title: "Claude · settimana", symbol: "calendar"),
        Info(id: "cpu", title: "CPU", symbol: "cpu"),
        Info(id: "ram", title: "RAM usata / libera", symbol: "memorychip"),
        Info(id: "battery", title: "Batteria", symbol: "battery.100"),
        Info(id: "spacer", title: "Spazio flessibile", symbol: "arrow.left.and.right"),
        Info(id: "trash", title: "Cestino", symbol: "trash"),
        Info(id: "brightness", title: "Luminosità schermo (slider)", symbol: "sun.max"),
        Info(id: "volume", title: "Volume (slider)", symbol: "speaker.wave.2"),
        Info(id: "kbBrightness", title: "Luminosità tastiera (slider)", symbol: "light.max"),
        Info(id: "mute", title: "Muto", symbol: "speaker.slash"),
        Info(id: "play", title: "Play / Pausa", symbol: "playpause"),
    ]

    static let defaults: [WidgetItem] = all.map { WidgetItem(id: $0.id, enabled: true) }

    static func info(_ id: String) -> Info? { all.first { $0.id == id } }
}

enum ButtonSize: Int, CaseIterable, Identifiable {
    case small, medium, large
    var id: Int { rawValue }
    var title: String { ["Piccoli", "Medi", "Grandi"][rawValue] }
    var scale: CGFloat { [1.0, 1.2, 1.4][rawValue] }
    var symbolSize: CGFloat { [14, 16, 18][rawValue] }
}

enum ButtonShape: Int, CaseIterable, Identifiable {
    case rounded, pill, square
    var id: Int { rawValue }
    var title: String { ["Arrotondato", "Pillola", "Quadrato"][rawValue] }
    var radius: CGFloat { [8, 15, 2][rawValue] }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    @Published var items: [WidgetItem] { didSet { save() } }
    @Published var showIDEControls: Bool { didSet { save() } }
    @Published var releaseOnTyping: Bool { didSet { save() } }
    @Published var touchBarVisible: Bool { didSet { save() } }
    @Published var suggestionsInIDE: Bool { didSet { save() } }
    @Published var buttonSize: ButtonSize { didSet { save() } }
    @Published var buttonShape: ButtonShape { didSet { save() } }
    @Published var statsInterval: Double { didSet { save() } }
    @Published var claudeIntervalMinutes: Double { didSet { save() } }

    private init() {
        var stored: [WidgetItem] = []
        if let data = defaults.data(forKey: "items"), let decoded = try? JSONDecoder().decode([WidgetItem].self, from: data) {
            // The old +/- buttons were replaced by sliders: start from the new default layout.
            if decoded.contains(where: { $0.id == "brightDown" }) { defaults.removeObject(forKey: "items") } else {
            stored = decoded.filter { WidgetCatalog.info($0.id) != nil }
            }
        }
        // Widgets added in newer versions are appended so existing layouts keep working.
        for item in WidgetCatalog.defaults where !stored.contains(where: { $0.id == item.id }) { stored.append(item) }
        items = stored
        showIDEControls = defaults.object(forKey: "showIDEControls") as? Bool ?? true
        releaseOnTyping = defaults.object(forKey: "releaseOnTyping") as? Bool ?? true
        touchBarVisible = defaults.object(forKey: "touchBarVisible") as? Bool ?? true
        suggestionsInIDE = defaults.object(forKey: "suggestionsInIDE") as? Bool ?? true
        buttonSize = ButtonSize(rawValue: defaults.integer(forKey: "buttonSize")) ?? .small
        buttonShape = ButtonShape(rawValue: defaults.integer(forKey: "buttonShape")) ?? .rounded
        statsInterval = defaults.object(forKey: "statsInterval") as? Double ?? 2
        claudeIntervalMinutes = defaults.object(forKey: "claudeIntervalMinutes") as? Double ?? 2
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: "items") }
        defaults.set(showIDEControls, forKey: "showIDEControls")
        defaults.set(releaseOnTyping, forKey: "releaseOnTyping")
        defaults.set(touchBarVisible, forKey: "touchBarVisible")
        defaults.set(suggestionsInIDE, forKey: "suggestionsInIDE")
        defaults.set(buttonSize.rawValue, forKey: "buttonSize")
        defaults.set(buttonShape.rawValue, forKey: "buttonShape")
        defaults.set(statsInterval, forKey: "statsInterval")
        defaults.set(claudeIntervalMinutes, forKey: "claudeIntervalMinutes")
    }

    func resetLayout() { items = WidgetCatalog.defaults }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { NSLog("TouchDev: launch at login failed: \(error)") }
        }
    }
}
