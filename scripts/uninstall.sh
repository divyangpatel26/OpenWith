#!/bin/zsh
# Removes OpenWith, its Finder extension and its settings.
set -euo pipefail
EXT_ID=app.openwith.OpenWith.FinderExtension
osascript -e 'quit app "OpenWith"' 2>/dev/null || true
pluginkit -e ignore -i "$EXT_ID" 2>/dev/null || true
pluginkit -r /Applications/OpenWith.app/Contents/PlugIns/OpenWithFinderExtension.appex 2>/dev/null || true
rm -rf /Applications/OpenWith.app
defaults delete app.openwith.OpenWith 2>/dev/null || true
echo "OpenWith removed."
