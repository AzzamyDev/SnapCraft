#!/bin/bash
# Build lalu buat dist/SnapCraft-<versi>.dmg untuk dibagikan.
# Jika ada sertifikat Developer ID, itu yang dipakai. Jika tidak, tanda tangan ad-hoc:
# sertifikat Apple Development memuat email pembuatnya, jadi tidak ikut dibagikan.
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/SnapCraft"
APP="$STAGE/SnapCraft.app"
mkdir "$STAGE"
ditto --noextattr "$HOME/Applications/SnapCraft.app" "$APP"
# Info debug memuat path folder di Mac pembuatnya.
strip -S -x "$APP/Contents/MacOS/SnapCraft" 2>/dev/null
ID="$(security find-identity -v -p codesigning | awk '/Developer ID Application/ && !f {print $2; f=1}')"
if [ -n "$ID" ]; then
  OPTS=(--force --options runtime --timestamp --sign "$ID")
else
  OPTS=(--force --sign -)
fi
codesign "${OPTS[@]}" "$APP/Contents/Frameworks/libonnxruntime.dylib"
codesign "${OPTS[@]}" "$APP"
codesign --verify --deep --strict "$APP"
ln -s /Applications "$STAGE/Applications"
cp LICENSE "$STAGE/LICENSE.txt"
cat > "$STAGE/Read Me First.txt" <<'T'
SnapCraft - macOS 15+, Apple silicon

ENGLISH
1. Drag SnapCraft into Applications, then open it.
2. macOS will say it can't verify the app, because it is not notarized by Apple.
   Click Done, open System Settings > Privacy & Security, scroll down, and click
   Open Anyway next to SnapCraft. You only do this once per version.
3. Allow SnapCraft in Privacy & Security > Screen & System Audio Recording,
   then reopen the app.
4. SnapCraft has no Dock icon. Look for it in the menu bar.

BAHASA INDONESIA
1. Seret SnapCraft ke Applications, lalu buka.
2. macOS akan bilang app ini tidak bisa diverifikasi, karena belum dinotarisasi
   Apple. Klik Selesai, buka System Settings > Privacy & Security, gulir ke bawah,
   lalu klik Open Anyway di samping SnapCraft. Cukup sekali untuk tiap versi.
3. Izinkan SnapCraft di Privacy & Security > Screen & System Audio Recording,
   lalu buka ulang app-nya.
4. SnapCraft tidak punya ikon Dock. Cari ikonnya di menu bar.
T
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
mkdir -p dist
OUT="dist/SnapCraft-$VERSION.dmg"
hdiutil create -volname SnapCraft -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov -quiet "$OUT"
hdiutil verify -quiet "$OUT"
[ -n "$ID" ] || echo "CATATAN: belum dinotarisasi. Penerima perlu menekan Open Anyway sekali."
echo "Selesai: $OUT"
