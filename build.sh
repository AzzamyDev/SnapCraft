#!/bin/bash
# Test, build, lalu pasang SnapCraft.app ke ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"
# Pakai Xcode penuh jika xcode-select masih menunjuk ke Command Line Tools.
if ! xcodebuild -version >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
VERSION="$(tr -d '[:space:]' < VERSION)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "File VERSION harus berformat 1.2.3, isinya: $VERSION"; exit 1; }
# Nomor build = jumlah commit, jadi selalu naik. Di luar git: 0.
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 0)"
swift test
swift build -c release
BIN="$(swift build -c release --show-bin-path)/SnapCraft"
APP="$HOME/Applications/SnapCraft.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$APP/Contents/Resources/OCR"
cp -R Resources/OCR "$APP/Contents/Resources/OCR"
mkdir -p "$APP/Contents/Frameworks"
rm -f "$APP/Contents/Frameworks/libonnxruntime.dylib"
mv "$APP/Contents/Resources/OCR/libonnxruntime.dylib" "$APP/Contents/Frameworks/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.snapcraft.app</string>
<key>CFBundleName</key><string>SnapCraft</string>
<key>CFBundleExecutable</key><string>SnapCraft</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
/usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $VERSION" -c "Set CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
# Hapus dulu: menimpa binary yang sedang berjalan merusak tanda tangannya.
rm -f "$APP/Contents/MacOS/SnapCraft"
cp "$BIN" "$APP/Contents/MacOS/SnapCraft"
ID="$(security find-identity -v -p codesigning | awk '/Apple Development/ && !f {print $2; f=1}')"
if [ -z "$ID" ]; then
  echo "PERINGATAN: sertifikat Apple Development tidak ada. Izin rekam layar akan diminta ulang tiap build."
  echo "Buat di Xcode > Settings > Accounts > Manage Certificates."
  ID="-"
fi
codesign --force --sign "$ID" "$APP/Contents/Frameworks/libonnxruntime.dylib"
codesign --force --sign "$ID" "$APP"
# Supaya Finder memuat ulang ikon.
touch "$APP"
echo "Selesai: $APP (versi $VERSION, build $BUILD)"
