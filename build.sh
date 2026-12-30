#!/bin/zsh
# Builds "Limbus Launcher.app" next to this script.
set -e
cd "${0:A:h}"
APP="Limbus Launcher.app"
mkdir -p build "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos14.0 src/*.swift -o "$APP/Contents/MacOS/LimbusLauncher"
if [[ ! -f build/AppIcon.icns ]]; then
  swift icon.swift build/icon.png
  mkdir -p build/AppIcon.iconset
  for s in 16 32 128 256 512; do
    sips -z $s $s build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"
# PlayCover (GPLv3) ships unmodified inside the launcher, with its licence.
if [[ ! -f vendor/PlayCover.zip ]]; then
  [[ -d /Applications/PlayCover.app ]] || { echo "Install PlayCover first, so it can be bundled."; exit 1; }
  ditto -c -k --keepParent /Applications/PlayCover.app vendor/PlayCover.zip
fi
cp vendor/PlayCover.zip vendor/PlayCover-LICENSE.txt "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>LimbusLauncher</string>
  <key>CFBundleIdentifier</key><string>local.limbus-launcher</string>
  <key>CFBundleName</key><string>Limbus Launcher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# A stable certificate lets macOS remember folder permissions between builds.
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}"
codesign --force --sign "${SIGN_ID:--}" "$APP"
echo "Built $PWD/$APP"
