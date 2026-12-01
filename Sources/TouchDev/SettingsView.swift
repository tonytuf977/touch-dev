import SwiftUI
import ApplicationServices

struct SettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        TabView {
            GeneralTab(settings: settings)
                .tabItem { Label("Generali", systemImage: "gearshape") }
            LayoutTab(settings: settings)
                .tabItem { Label("Touch Bar", systemImage: "rectangle.3.group") }
            ClaudeTab(settings: settings)
                .tabItem { Label("Claude", systemImage: "sparkles") }
            AboutTab()
                .tabItem { Label("Info", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 460)
    }
}

private struct GeneralTab: View {
    @ObservedObject var settings: AppSettings
    @State private var accessibility = AXIsProcessTrusted()

    var body: some View {
        Form {
            Section("Comportamento") {
                Toggle("Apri TouchDev al login", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
                Toggle("Mostra la Touch Bar di TouchDev", isOn: $settings.touchBarVisible)
                Toggle("Restituisci la Touch Bar a macOS quando scrivo (suggerimenti ed emoji)", isOn: $settings.releaseOnTyping)
                Toggle("Mostra i controlli Run/Debug negli IDE", isOn: $settings.showIDEControls)
                Toggle("Suggerimenti anche in VS Code/IntelliJ quando scrivo nei prompt (non nell'editor)", isOn: $settings.suggestionsInIDE)
            }
            Section("Aspetto dei pulsanti") {
                Picker("Dimensione", selection: $settings.buttonSize) {
                    ForEach(ButtonSize.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                Picker("Forma", selection: $settings.buttonShape) {
                    ForEach(ButtonShape.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
            }
            Section("Aggiornamento statistiche") {
                HStack {
                    Slider(value: $settings.statsInterval, in: 1...10, step: 1)
                    Text("\(Int(settings.statsInterval)) s").monospacedDigit().frame(width: 40, alignment: .trailing)
                }
            }
            Section("Permessi") {
                HStack {
                    Label(accessibility ? "Accessibilità concessa" : "Accessibilità mancante",
                          systemImage: accessibility ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(accessibility ? .green : .orange)
                    Spacer()
                    Button("Apri Impostazioni di Sistema") {
                        KeySender.ensureAccessibility()
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                }
                HStack {
                    Text("Automazione → Finder (per il Cestino)")
                    Spacer()
                    Button("Apri") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in accessibility = AXIsProcessTrusted() }
    }
}

private struct LayoutTab: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trascina per cambiare l'ordine, usa l'interruttore per mostrare o nascondere. Lo \"spazio flessibile\" separa il gruppo a sinistra da quello a destra.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.top, 10)

            List {
                ForEach($settings.items) { $item in
                    if let info = WidgetCatalog.info(item.id) {
                        HStack(spacing: 10) {
                            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                            Image(systemName: info.symbol).frame(width: 22).foregroundStyle(.secondary)
                            Text(info.title)
                            Spacer()
                            Toggle("", isOn: $item.enabled).labelsHidden().toggleStyle(.switch)
                        }
                        .padding(.vertical, 3)
                    }
                }
                .onMove { settings.items.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.inset)

            HStack {
                Spacer()
                Button("Ripristina predefiniti") { settings.resetLayout() }
            }
            .padding([.horizontal, .bottom])
        }
    }
}

private struct ClaudeTab: View {
    @ObservedObject var settings: AppSettings
    private let binary = ["/opt/homebrew/bin/codexbar", "/usr/local/bin/codexbar"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    var body: some View {
        Form {
            Section("Consumi Claude") {
                HStack {
                    Label(binary != nil ? "CodexBar trovato" : "CodexBar non installato",
                          systemImage: binary != nil ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(binary != nil ? .green : .red)
                    Spacer()
                    if let binary { Text(binary).font(.caption).foregroundStyle(.secondary) }
                }
                if binary == nil {
                    Text("Installa con: brew install --cask codexbar").font(.system(.callout, design: .monospaced))
                }
                HStack {
                    Text("Aggiorna ogni")
                    Slider(value: $settings.claudeIntervalMinutes, in: 1...30, step: 1)
                    Text("\(Int(settings.claudeIntervalMinutes)) min").monospacedDigit().frame(width: 52, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 96, height: 96)
            Text("TouchDev").font(.title.bold())
            Text("Versione 0.2").foregroundStyle(.secondary)
            Text("Touch Bar per sviluppatori: consumi Claude, risorse di sistema, Run/Debug e cestino.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
