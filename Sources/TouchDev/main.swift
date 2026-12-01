import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = TouchBarController()
    private let settings = AppSettings.shared
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var visibilityItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = Self.loadResource("AppIcon", ext: "icns").flatMap({ NSImage(contentsOf: $0) }) {
            NSApp.applicationIconImage = icon
        }
        setUpStatusItem()
        KeySender.ensureAccessibility()
        controller.start()
    }

    private static func loadResource(_ name: String, ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext)
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let url = Self.loadResource("MenuBarIcon", ext: "png"), let image = NSImage(contentsOf: url) {
            if let retina = Self.loadResource("MenuBarIcon@2x", ext: "png"), let rep = NSImageRep(contentsOf: retina) {
                image.addRepresentation(rep)
            }
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.image = NSImage(systemSymbolName: "rectangle.3.group", accessibilityDescription: "TouchDev")
        }
        item.button?.toolTip = "TouchDev"

        let menu = NSMenu()
        menu.delegate = self
        let title = menu.addItem(withTitle: "TouchDev", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(.separator())
        menu.addItem(withTitle: "Impostazioni…", action: #selector(openSettings), keyEquivalent: ",").target = self
        let visibility = menu.addItem(withTitle: "Touch Bar attiva", action: #selector(toggleVisibility), keyEquivalent: "")
        visibility.target = self
        visibilityItem = visibility
        menu.addItem(.separator())
        menu.addItem(withTitle: "Esci da TouchDev", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        visibilityItem?.state = settings.touchBarVisible ? .on : .off
    }

    @objc private func toggleVisibility() { settings.touchBarVisible.toggle() }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(settings: settings)))
            window.title = "Impostazioni di TouchDev"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
