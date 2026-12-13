#!/bin/sh
# Builds MacCleaner.app and installs it in ~/Applications.
# Set SIGN_IDENTITY to a code signing certificate so macOS remembers permissions.
set -eu
cd "$(dirname "$0")/.."

swift build -c release
app=dist/MacCleaner.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp assets/AppIcon.icns "$app/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/MacCleaner" "$app/Contents/MacOS/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.maccleaner</string>
  <key>CFBundleName</key><string>MacCleaner</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>MacCleaner</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
# Quit the old copy, or it would keep running after being replaced.
pkill -f "$HOME/Applications/MacCleaner.app/Contents/MacOS/MacCleaner" || true
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/MacCleaner.app"
cp -R "$app" "$HOME/Applications/"
echo "Installed $HOME/Applications/MacCleaner.app"
