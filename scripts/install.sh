#!/bin/zsh
# Installs build/OpenWith.app into /Applications and turns on its Finder extension.
set -euo pipefail
cd "${0:A:h}/.."
EXT_ID=app.openwith.OpenWith.FinderExtension
osascript -e 'quit app "OpenWith"' 2>/dev/null || true
rm -rf /Applications/OpenWith.app
cp -R build/OpenWith.app /Applications/OpenWith.app
# Register with Launch Services so the extension is discovered (and survives restarts).
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R /Applications/OpenWith.app
pluginkit -a /Applications/OpenWith.app/Contents/PlugIns/OpenWithFinderExtension.appex
pluginkit -e use -i "$EXT_ID"
pluginkit -m -v -i "$EXT_ID"
# Finder keeps its connection to the previous copy of the extension until it relaunches.
# Its windows reopen on their own.
killall Finder 2>/dev/null || true
open /Applications/OpenWith.app
