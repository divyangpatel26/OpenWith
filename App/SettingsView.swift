import SwiftUI
import FinderSync

struct SettingsView: View {
    @AppStorage(SharedSettings.Key.terminalEnabled, store: SharedSettings.defaults)
    private var terminalEnabled = true
    @AppStorage(SharedSettings.Key.vscodeEnabled, store: SharedSettings.defaults)
    private var vscodeEnabled = true
    @AppStorage(SharedSettings.Key.showOnItems, store: SharedSettings.defaults)
    private var showOnItems = true

    @State private var extensionEnabled = FIFinderSyncController.isExtensionEnabled
    @State private var installed: [TargetApp: Bool] = [:]

    var body: some View {
        Form {
            Section {
                ExtensionStatusRow(enabled: extensionEnabled)
            }

            Section {
                AppToggleRow(app: .terminal, isOn: $terminalEnabled,
                             installed: installed[.terminal] ?? true)
                AppToggleRow(app: .vscode, isOn: $vscodeEnabled,
                             installed: installed[.vscode] ?? true)
            } header: {
                Text("Context menu items")
            } footer: {
                Text("Right-click empty space in any Finder window to open that folder.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(isOn: $showOnItems) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Also show when right-clicking files and folders")
                        Text("A folder opens itself. A file opens the folder that contains it.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        extensionEnabled = FIFinderSyncController.isExtensionEnabled
        installed = Dictionary(uniqueKeysWithValues: TargetApp.allCases.map { ($0, $0.isInstalled) })
    }
}

private struct ExtensionStatusRow: View {
    let enabled: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: enabled ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(enabled ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(enabled ? "Finder extension is on" : "Finder extension is off")
                    .font(.headline)
                Text(enabled
                     ? "The menu items appear in Finder now and after a restart."
                     : "Turn on “OpenWith” under File Providers / Finder extensions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(enabled ? "Manage…" : "Turn On…") {
                FIFinderSyncController.showExtensionManagementInterface()
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AppToggleRow: View {
    let app: TargetApp
    @Binding var isOn: Bool
    let installed: Bool

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(app: app)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.menuTitle)
                if !installed {
                    HStack(spacing: 4) {
                        Text("\(app.displayName) isn’t installed. The item stays hidden.")
                        if let url = app.downloadURL {
                            Link("Download", destination: url)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

private struct AppIcon: View {
    let app: TargetApp

    var body: some View {
        if let url = app.applicationURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 28, height: 28)
        } else {
            Image(systemName: "app.dashed")
                .font(.system(size: 22))
                .frame(width: 28, height: 28)
                .foregroundStyle(.secondary)
        }
    }
}
