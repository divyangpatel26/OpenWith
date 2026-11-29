#!/bin/zsh
# Builds a universal (arm64 + x86_64) Release build into build/OpenWith.app
set -euo pipefail
cd "${0:A:h}/.."
xcodegen generate --quiet
xcodebuild -project OpenWith.xcodeproj -scheme OpenWith -configuration Release \
  -derivedDataPath build/DerivedData \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  ${CODE_SIGN_IDENTITY:+CODE_SIGN_IDENTITY="$CODE_SIGN_IDENTITY"} \
  ${DEVELOPMENT_TEAM:+DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM"} \
  build -quiet
APP=build/DerivedData/Build/Products/Release/OpenWith.app
[[ -d $APP ]] || { echo "Build failed"; exit 1; }
rm -rf build/OpenWith.app && cp -R "$APP" build/OpenWith.app
echo "Built build/OpenWith.app"
lipo -archs build/OpenWith.app/Contents/MacOS/OpenWith
