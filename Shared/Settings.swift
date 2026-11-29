import AppKit

/// Settings shared between the app (writer) and the Finder extension (reader).
///
/// The main app is not sandboxed, so its preferences live in
/// `~/Library/Preferences/app.openwith.OpenWith.plist`. The sandboxed extension
/// reads that domain through the
/// `com.apple.security.temporary-exception.shared-preference.read-only`
/// entitlement. That avoids App Groups, so it works with or without a team ID.
/// cfprefsd keeps both processes in sync, so changes take effect on the next
/// right-click.
enum SharedSettings {
    static let suiteName = "app.openwith.OpenWith"

    enum Key {
        static let terminalEnabled = "terminalEnabled"
        static let vscodeEnabled = "vscodeEnabled"
        static let showOnItems = "showOnSelectedItems"
    }

    /// In the app this is its own (standard) defaults. In the extension it's the
    /// app's domain, read through the shared-preference entitlement.
    static let defaults: UserDefaults = {
        if Bundle.main.bundleIdentifier == suiteName { return .standard }
        return UserDefaults(suiteName: suiteName) ?? .standard
    }()

    static func bool(_ key: String, default value: Bool = true) -> Bool {
        defaults.object(forKey: key) as? Bool ?? value
    }
}

/// An app the menu can open a folder in.
enum TargetApp: String, CaseIterable, Identifiable {
    case terminal
    case vscode

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .terminal: return "Terminal"
        case .vscode: return "Visual Studio Code"
        }
    }

    var menuTitle: String { "Open in \(displayName)" }

    var settingsKey: String {
        switch self {
        case .terminal: return SharedSettings.Key.terminalEnabled
        case .vscode: return SharedSettings.Key.vscodeEnabled
        }
    }

    /// Bundle identifiers in order of preference.
    var bundleIdentifiers: [String] {
        switch self {
        case .terminal: return ["com.apple.Terminal"]
        case .vscode: return ["com.microsoft.VSCode", "com.microsoft.VSCodeInsiders"]
        }
    }

    var downloadURL: URL? {
        switch self {
        case .terminal: return nil // Built into macOS.
        case .vscode: return URL(string: "https://code.visualstudio.com/download")
        }
    }

    var isEnabled: Bool { SharedSettings.bool(settingsKey) }

    /// Resolves the installed app through Launch Services, wherever it lives.
    var applicationURL: URL? {
        for id in bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                return url
            }
        }
        return nil
    }

    var isInstalled: Bool { applicationURL != nil }
}
