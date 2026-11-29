# OpenWith

A small native macOS app that adds **Open in Terminal** and **Open in Visual Studio Code** to Finder's right-click menu. The items also appear when you right-click **empty space inside a folder**, like in Windows File Explorer.

- Right-click empty space in a folder: opens *that folder*.
- Right-click a folder: opens that folder. Right-click a file: opens the folder that contains it. (You can turn this off.)
- An optional toolbar button does the same thing (Finder › View › Customize Toolbar…).
- You can turn each item on or off in the app. Changes apply on the next right-click.
- If an app isn't installed, its item is hidden and the settings window shows a download link.
- Universal binary (Apple Silicon + Intel). Requires macOS 13 or later. Tested on macOS 27.2.
- No login item and no background daemon. See [Resource use](#resource-use).

## Install (build from source)

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
./scripts/build.sh
```

```bash
./scripts/install.sh
```

`install.sh` copies the app to `/Applications`, registers and turns on the Finder extension, relaunches Finder, and opens the settings window. If the extension shows as off, click **Turn On…** in the app (or go to System Settings › General › Login Items & Extensions › File Providers / Finder extensions).

To remove everything:

```bash
./scripts/uninstall.sh
```

## Why a Finder Sync extension

I compared the ways a third-party app can add items to Finder's menus:

| Approach | Right-click on empty space in a folder? | Notes |
|---|---|---|
| **Finder Sync extension** (`FIFinderSync`) | **Yes**, through `FIMenuKind.contextualMenuForContainer` | Also covers selected items, the sidebar and a toolbar button. Finder runs it on demand. |
| Services (`NSServices`) | No | Shows only when files or folders are selected, inside the Services/Quick Actions submenu. |
| Automator / Shortcuts Quick Actions | No | Same as Services: they need a selection. |
| File Provider extension | Only for its own sync domain | Meant for cloud-sync apps. It can't add menus to ordinary folders. |
| Injecting code into Finder (SIMBL-style) | Technically | Needs SIP turned off, breaks with OS updates, and isn't acceptable for a shipping app. |

Only Finder Sync gives a supported menu for empty space in a folder. I checked this on macOS 27.2: when you right-click empty space, Finder calls the extension with menu kind 1 (`contextualMenuForContainer`).

### Things I learned while verifying (and how the code handles them)

1. **Which folders get the menu.** Finder only asks an extension for menus inside its `directoryURLs`. Setting `nil` doesn't work (Apple DTS confirmed this), so the extension monitors `/`, your home folder (on its own because of the APFS Data volume) and each mounted volume. Finder still won't show it in a few system locations such as `/Applications`. Apple notes that Finder Sync "was never designed" as a general menu tool, so if another active Finder Sync extension claims the same folders, Finder may use that one instead.
2. **Menu icons must be plain bitmaps.** Finder copies the menu into its own process. Items whose icon came straight from `NSWorkspace.icon(forFile:)` were silently dropped, so the extension draws each icon into a 16pt bitmap first.
3. **Sandboxed extensions can't launch apps with a folder.** Calling `NSWorkspace.open(_:withApplicationAt:)` from the extension failed with "could not be launched because a miscellaneous error occurred". The extension sends `openwith://open?app=…&path=…` to the main app instead. The main app isn't sandboxed. It opens the folder with no window or Dock icon, then quits.
4. **Settings without App Groups.** The extension reads the app's preferences through the `temporary-exception.shared-preference.read-only` entitlement. That works with ad-hoc signing, and changes show up on the next right-click.
5. **After you install or update the extension, Finder needs to relaunch.** `install.sh` does this.

## How folders are opened

| Item | Mechanism | Result |
|---|---|---|
| Open in Terminal | `NSWorkspace.open([folder], withApplicationAt: Terminal.app)` | New Terminal window whose shell starts in that folder |
| Open in VS Code | Same, with VS Code (`com.microsoft.VSCode`, then Insiders) | Opens the folder as a workspace, the same as `code <folder>`, but doesn't need the `code` command on your PATH |

Apps are found through Launch Services by bundle ID, so they work from any install location.

## Resource use

- **Finder** starts the extension when it needs it and stops it later. It has no timers or file watchers.
- **The app** runs only while its settings window is open. A menu click starts it for under a second.
- No login item and no launch agent. After a restart, macOS loads the extension from `/Applications/OpenWith.app` because it's registered with pluginkit.

## Project layout

```
project.yml                     XcodeGen spec (generates OpenWith.xcodeproj)
App/                            Settings window + URL launcher (not sandboxed)
FinderExtension/FinderSync.swift  The Finder Sync extension (sandboxed)
Shared/Settings.swift           Shared settings keys + target app definitions
scripts/                        build / install / uninstall / icon generator
```

To add another app (iTerm, Cursor, …), add a case to `TargetApp` in `Shared/Settings.swift` and a toggle in `App/SettingsView.swift`.

## Distributing to other Macs

Local builds are signed ad hoc, which is fine on the Mac that built them. To share the app:

1. Sign with a **Developer ID Application** certificate. Set `DEVELOPMENT_TEAM` and `CODE_SIGN_IDENTITY="Developer ID Application"` (see `scripts/build.sh`). Hardened Runtime is already on.
2. Notarize with `xcrun notarytool submit … --wait`, then run `xcrun stapler staple OpenWith.app`.

The extension uses `temporary-exception` entitlements, so the app can't go on the Mac App Store as it is. Developer ID distribution is fine.

## Troubleshooting

- **No menu items:** make sure the extension is on (the app shows its status), then run `killall Finder`. Check the extension's state with `pluginkit -m -v -i app.openwith.OpenWith.FinderExtension` (`+` = on).
- **Managed Macs:** MDM profiles or security software (e.g. Microsoft Defender) can block third-party Finder extensions without telling you, even when System Settings shows them as on.
- **Logs:** `/usr/bin/log stream --predicate 'subsystem == "app.openwith.OpenWith"' --debug`
