import AppKit
import SwiftUI
import os

private let log = Logger(subsystem: "app.openwith.OpenWith", category: "App")

/// The app has two roles:
///
/// 1. **Settings window**, when you open it from Launchpad or the Finder.
/// 2. **Launcher**, when the Finder extension sends it an
///    `openwith://open?app=…&path=…` URL. App extensions are sandboxed, and
///    macOS doesn't let them launch other apps with a folder. So the extension
///    passes the request here. In this role the app shows no window or Dock
///    icon, opens the folder, and quits right after, so nothing stays running.
@main
enum Main {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var pendingLaunches = 0
    private var launchedForURL = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Info.plist sets LSUIElement, so the app starts with no Dock icon. It
        // switches to a regular app only when it shows the settings window.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURLEvent(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A launch caused by a URL delivers the URL event before this point.
        // Any other launch (Finder, Dock, `open`) opens the settings window.
        if !launchedForURL { showSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // MARK: - Settings window

    private func showSettings() {
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView().frame(width: 460, height: 420))
            let window = NSWindow(contentViewController: hosting)
            window.title = "OpenWith"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - URL handling

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: string), url.scheme == "openwith" else { return }
        launchedForURL = true
        // Quit afterwards unless the settings window is open.
        handle(url, quitWhenDone: window?.isVisible != true)
    }

    private func handle(_ url: URL, quitWhenDone: Bool) {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { query.first { $0.name == name }?.value }

        switch url.host {
        case "open":
            guard let app = value("app").flatMap(TargetApp.init(rawValue:)),
                  let path = value("path") else { break }
            open(URL(fileURLWithPath: path, isDirectory: true), in: app, quitWhenDone: quitWhenDone)
            return
        case "settings":
            showSettings()
            return
        default:
            break
        }
        if quitWhenDone { NSApp.terminate(nil) }
    }

    private func open(_ folder: URL, in app: TargetApp, quitWhenDone: Bool) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else {
            log.error("Not a folder: \(folder.path, privacy: .public)")
            if quitWhenDone { NSApp.terminate(nil) }
            return
        }
        guard let appURL = app.applicationURL else {
            showMissingAlert(for: app)
            if quitWhenDone { NSApp.terminate(nil) }
            return
        }

        // Handing a folder to Terminal opens a new shell window with that folder
        // as its working directory. Handing it to VS Code opens the folder as a
        // workspace, the same as `code <folder>`, without needing `code` on PATH.
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        pendingLaunches += 1
        NSWorkspace.shared.open([folder], withApplicationAt: appURL, configuration: config) { _, error in
            DispatchQueue.main.async {
                if let error {
                    log.error("Open failed: \(error.localizedDescription, privacy: .public)")
                    self.showError(error, app: app)
                }
                self.pendingLaunches -= 1
                if quitWhenDone && self.pendingLaunches == 0 && self.window?.isVisible != true {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    // MARK: - Alerts

    private func showMissingAlert(for app: TargetApp) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "\(app.displayName) isn’t installed"
        alert.informativeText = "OpenWith couldn’t find \(app.displayName) on this Mac. Install it, then try again."
        if app.downloadURL != nil { alert.addButton(withTitle: "Download") }
        alert.addButton(withTitle: "OK")
        if alert.runModal() == .alertFirstButtonReturn, let url = app.downloadURL {
            NSWorkspace.shared.open(url)
        }
    }

    private func showError(_ error: Error, app: TargetApp) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert(error: error)
        alert.messageText = "Couldn’t open the folder in \(app.displayName)"
        alert.runModal()
    }
}
