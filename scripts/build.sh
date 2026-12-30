#!/bin/bash
# Compile « build/Panorama.app » et lance ses tests. Utilisé aussi par Homebrew.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/Panorama.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN="$APP/Contents/MacOS/Panorama"
# ARCHS="arm64 x86_64" : app universelle, pour les Mac Apple et Intel (celle jointe aux releases).
read -ra archs <<< "${ARCHS:-$(uname -m)}"
if [ "${#archs[@]}" -eq 1 ]; then
  swiftc -O -swift-version 5 -parse-as-library -target "${archs[0]}-apple-macos13.0" ./*.swift -o "$BIN"
else
  slices=()
  for arch in "${archs[@]}"; do
    swiftc -O -swift-version 5 -parse-as-library -target "$arch-apple-macos13.0" ./*.swift -o "build/Panorama-$arch"
    slices+=("build/Panorama-$arch")
  done
  lipo -create "${slices[@]}" -output "$BIN"
  rm -f "${slices[@]}"
fi
plutil -lint -s Info.plist
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# SIGN_IDENTITY="Developer ID Application: …" : signature Apple, que macOS reconnaît d'une version à l'autre
# (les autorisations Accessibilité et Enregistrement de l'écran sont gardées). Sinon, signature ad hoc.
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
  codesign --verify --strict "$APP"
else
  codesign --force --sign - "$APP"
fi
"$APP/Contents/MacOS/Panorama" --selftest
echo "Compilation et tests OK : $APP"
