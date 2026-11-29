import Cocoa
import FinderSync
import os

private let log = Logger(subsystem: "app.openwith.OpenWith", category: "FinderExtension")

/// Finder Sync extension that adds "Open in Terminal" / "Open in Visual Studio Code"
/// to Finder's context menus, including a right-click on empty space inside a
/// folder window (`.contextualMenuForContainer`).
///
/// Finder starts this process on demand and stops it when it isn't needed.
/// It runs no timers or monitors of its own.
final class FinderSync: FIFinderSync {
    /// Which menu Finder last asked for, so the action can resolve the right folder.
    private var lastMenuKind: FIMenuKind = .contextualMenuForContainer

    override init() {
        super.init()
        // Finder Sync only shows menus inside monitored directories. Monitoring
        // "/" covers every local volume path, including the Desktop and home.
        // (Finder itself excludes a few system locations such as /Applications.)
        // External volumes are added as they mount.
        var urls: Set<URL> = [URL(fileURLWithPath: "/"), Self.realHomeDirectory]
        if let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                                                options: [.skipHiddenVolumes]) {
            urls.formUnion(volumes)
        }
        FIFinderSyncController.default().directoryURLs = urls
        log.debug("Extension started; monitoring \(urls.map(\.path).sorted().joined(separator: ", "), privacy: .public)")

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(volumesChanged),
                           name: NSWorkspace.didMountNotification, object: nil)
    }

    /// The user's real home folder. Inside the sandbox, NSHomeDirectory() points
    /// to the extension's container, so read it from the user database instead.
    private static var realHomeDirectory: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return URL(fileURLWithPath: "/Users", isDirectory: true)
    }

    override func beginObservingDirectory(at url: URL) {
        log.debug("Observing \(url.path, privacy: .public)")
    }

    @objc private func volumesChanged(_ note: Notification) {
        guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
        var urls = FIFinderSyncController.default().directoryURLs ?? []
        urls.insert(url)
        FIFinderSyncController.default().directoryURLs = urls
    }

    // MARK: - Toolbar button (optional: add it through Finder > View > Customize Toolbar)

    override var toolbarItemName: String { "Open With" }
    override var toolbarItemToolTip: String { "Open the current folder in Terminal or VS Code" }
    override var toolbarItemImage: NSImage {
        NSImage(systemSymbolName: "terminal", accessibilityDescription: "Open With")
            ?? NSImage(named: NSImage.actionTemplateName)!
    }

    // MARK: - Menus

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        log.debug("Menu requested: kind \(menuKind.rawValue, privacy: .public)")
        switch menuKind {
        case .contextualMenuForContainer, .toolbarItemMenu:
            break
        case .contextualMenuForItems, .contextualMenuForSidebar:
            guard SharedSettings.bool(SharedSettings.Key.showOnItems) else { return nil }
        @unknown default:
            return nil
        }
        lastMenuKind = menuKind

        let menu = NSMenu(title: "")
        for app in TargetApp.allCases where app.isEnabled {
            // Leave out apps that aren't installed, so the menu never offers a
            // dead action. The settings app shows their status and a download link.
            guard let appURL = app.applicationURL else { continue }
            let item = NSMenuItem(title: app.menuTitle,
                                  action: #selector(openAction(_:)),
                                  keyEquivalent: "")
            item.tag = TargetApp.allCases.firstIndex(of: app)!
            item.image = menuIcon(for: appURL)
            menu.addItem(item)
        }

        if menuKind == .toolbarItemMenu && menu.items.isEmpty {
            menu.addItem(withTitle: "No apps enabled. Open OpenWith settings…",
                         action: #selector(openSettings(_:)), keyEquivalent: "")
        }
        log.debug("Returning \(menu.items.count, privacy: .public) items; terminal=\(TargetApp.terminal.isEnabled, privacy: .public)/\(TargetApp.terminal.applicationURL?.path ?? "nil", privacy: .public) vscode=\(TargetApp.vscode.isEnabled, privacy: .public)/\(TargetApp.vscode.applicationURL?.path ?? "nil", privacy: .public)")
        return menu.items.isEmpty ? nil : menu
    }

    /// Finder copies the menu into its own process, so the icon must be a plain
    /// bitmap. The image NSWorkspace returns is drawn lazily by the system, and
    /// Finder drops menu items that carry it.
    private var iconCache: [URL: NSImage] = [:]

    private func menuIcon(for appURL: URL) -> NSImage? {
        if let cached = iconCache[appURL] { return cached }
        let source = NSWorkspace.shared.icon(forFile: appURL.path)
        let pixels = 32 // 16pt @2x
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        source.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        rep.size = NSSize(width: 16, height: 16)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        iconCache[appURL] = image
        return image
    }

    // MARK: - Actions

    @objc private func openAction(_ sender: NSMenuItem) {
        // Finder copies the menu, so only the tag survives. Look up the app by tag.
        guard TargetApp.allCases.indices.contains(sender.tag) else { return }
        let app = TargetApp.allCases[sender.tag]
        guard let folder = resolveFolder() else { return }
        launch(app, folder: folder)
    }

    @objc private func openSettings(_ sender: Any?) {
        openMainApp(URL(string: "openwith://settings")!)
    }

    /// The folder the user means:
    /// - empty space / toolbar: the folder the window is showing
    /// - a selected folder: that folder
    /// - a selected file: the folder that contains it
    private func resolveFolder() -> URL? {
        let controller = FIFinderSyncController.default()
        switch lastMenuKind {
        case .contextualMenuForItems, .contextualMenuForSidebar:
            if let first = controller.selectedItemURLs()?.first {
                return first.hasDirectoryPath || isDirectory(first) ? first : first.deletingLastPathComponent()
            }
            return controller.targetedURL()
        default:
            return controller.targetedURL()
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    /// Sandboxed extensions can't launch other apps with a folder, so pass the
    /// request to the main app. It opens the folder and quits right after.
    private func launch(_ app: TargetApp, folder: URL) {
        var comps = URLComponents()
        comps.scheme = "openwith"
        comps.host = "open"
        comps.queryItems = [URLQueryItem(name: "app", value: app.rawValue),
                            URLQueryItem(name: "path", value: folder.path)]
        guard let url = comps.url else { return }
        openMainApp(url)
    }

    private func openMainApp(_ url: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false // Let Terminal / VS Code take focus, not OpenWith.
        NSWorkspace.shared.open(url, configuration: config) { _, error in
            if let error {
                log.error("Couldn't reach OpenWith: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
