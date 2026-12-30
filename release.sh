#!/bin/zsh
# Builds the app and writes the website's download and update feed.
set -e
cd "${0:A:h}"
# Signed anonymously: a personal certificate would publish its owner's email.
SIGN_ID=- ./build.sh
APP="Limbus Launcher.app"
ZIP="site/public/LimbusLauncher.zip"
rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
cat > site/public/version.json <<JSON
{"version":"$VERSION","url":"https://limbus-launcher.toastty.workers.dev/LimbusLauncher.zip","sha256":"$SHA"}
JSON
./make-dmg.sh
echo "Release $VERSION ready. Publish with: cd site && wrangler deploy"
