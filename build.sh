#!/bin/bash
# Builds Plugd.app, Plugd.zip and Plugd.dmg with the command line tools.
# QUICK=1 is for testing on this Mac: this Mac's chip only, not optimized, no notarizing, and only Plugd.app.
set -euo pipefail
cd "$(dirname "$0")"
QUICK=${QUICK:-0}
if [ "$QUICK" = 1 ]; then NOTARIZE=0; fi

APP=Plugd.app
VERSION=0.5.1
BUILD=21   # Sparkle compares this number, so it goes up by one every release
# Owner's rule: every release opens with What's New slides made for it (WhatsNew in Sources/Updater.swift), never the plain list.
if ! grep -q "static let version = \"$VERSION\"" Sources/Updater.swift; then
  echo "No What's New slides for $VERSION: update WhatsNew in Sources/Updater.swift." >&2
  [ "${NOTARIZE:-1}" = 0 ] || exit 1   # a local test build only warns
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/bin" "$APP/Contents/Frameworks"

# Universal: Apple Silicon and Intel, macOS 12 and newer.
[ -f vendor/innoextract/innoextract ] || ./tools/innoextract.sh
[ -d vendor/sparkle ] || ./tools/sparkle.sh
OBJ=$(mktemp -d)
ARCHS=(arm64 x86_64); OPT=-O
if [ "$QUICK" = 1 ]; then ARCHS=("$(uname -m)"); OPT=-Onone; fi
PIDS=()
for a in "${ARCHS[@]}"; do   # both chips at once; each compile uses about one core
  swiftc $OPT -parse-as-library -target $a-apple-macos12.0 -F vendor/sparkle -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks Sources/*.swift -o "$OBJ/Plugd-$a" &
  PIDS+=($!)
done
for p in "${PIDS[@]}"; do wait "$p"; done   # set -e stops here when a compile fails
lipo -create "$OBJ"/Plugd-* -output "$APP/Contents/MacOS/Plugd"
rm -rf "$OBJ"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Plugd</string>
  <key>CFBundleDisplayName</key><string>Plugd</string>
  <key>CFBundleIdentifier</key><string>dev.almoayyad.plugd</string>
  <key>CFBundleExecutable</key><string>Plugd</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string><string>es</string><string>fr</string><string>it</string><string>nl</string><string>pl</string><string>pt</string><string>tr</string><string>ru</string><string>uk</string><string>ar</string><string>zh-Hans</string></array>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>Plugd</string>
  <key>SUFeedURL</key><string>https://plugd.almoayyad.dev/appcast.xml</string>
  <key>SUPublicEDKey</key><string>TpAfV3C6ywJEXiUYDqid4f8fZ58vLYMr3q2rZ8NXt9o=</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>
  <key>SURequireSignedFeed</key><true/>
</dict>
</plist>
EOF

# innoextract (zlib license), built from source by tools/innoextract.sh with Boost and liblzma linked in.
cp vendor/innoextract/innoextract "$APP/Contents/Resources/bin/innoextract"
# Signing: Developer ID + hardened runtime when that certificate is in the keychain, else ad-hoc (local only).
ID=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
if [ -n "$ID" ]; then SIGN=(codesign --force --options runtime --timestamp --sign "$ID"); else SIGN=(codesign --force --sign -); fi
"${SIGN[@]}" "$APP/Contents/Resources/bin/innoextract"
# Sparkle, Plugd's updater. Plugd isn't sandboxed, so Sparkle's XPC helpers aren't needed.
# Sign each part on its own, inside out; Sparkle's docs warn against --deep.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
ditto vendor/sparkle/Sparkle.framework "$SPARKLE"
rm -rf "$SPARKLE/Versions/B/XPCServices" "$SPARKLE/XPCServices"
"${SIGN[@]}" "$SPARKLE/Versions/B/Autoupdate"
"${SIGN[@]}" "$SPARKLE/Versions/B/Updater.app"
"${SIGN[@]}" "$SPARKLE"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Light, dark and tinted icon, compiled from brand/Plugd.icon by .github/workflows/icon.yml.
[ -f brand/Assets.car ] && cp brand/Assets.car "$APP/Contents/Resources/Assets.car"
cp THIRD_PARTY.md "$APP/Contents/Resources/THIRD_PARTY.md"
cp LICENSE NOTICE "$APP/Contents/Resources/"   # the GPL asks that the license travels with the app
cp vendor/sparkle/LICENSE "$APP/Contents/Resources/Sparkle-LICENSE.txt"
cp CHANGELOG.md "$APP/Contents/Resources/CHANGELOG.md"   # What's New
# Languages: English is the text in the code, the others come from tools/strings.py.
python3 tools/strings.py >/dev/null
cp -R Localization/*.lproj "$APP/Contents/Resources/"
"${SIGN[@]}" "$APP"
if [ "$QUICK" = 1 ]; then echo "built $(pwd)/$APP (quick: $(uname -m) only, for testing, not for release)"; exit 0; fi
# Notarize (Apple's malware check) when the "plugd" notarytool profile exists; NOTARIZE=0 skips it.
NOTARY=""
if [ -n "$ID" ] && [ "${NOTARIZE:-1}" = 1 ]; then
  # Stop here when the login fails (network, expired password, a new Apple agreement): a quiet skip would
  # leave a signed Plugd.dmg that Gatekeeper blocks, and only the last word of the last line would say so.
  xcrun notarytool history --keychain-profile plugd >/dev/null || {
    echo "notarytool cannot log in with the 'plugd' profile. Fix it, or run NOTARIZE=0 ./build.sh for a local build." >&2; exit 1; }
  NOTARY=yes
  ditto -c -k --keepParent "$APP" Plugd.zip
  xcrun notarytool submit Plugd.zip --keychain-profile plugd --wait | tee /dev/stderr | grep 'status: Accepted' >/dev/null
  xcrun stapler staple "$APP"
fi
ditto -c -k --keepParent "$APP" Plugd.zip
# Sparkle's update feed, pointing at this zip on the GitHub release and signed with the key in the
# keychain (account "plugd"). Staged only: tools/publish.sh copies it into docs/ once the release is up
# and its zip matches this one.
if [ -n "$NOTARY" ]; then
  ./tools/appcast.sh "$VERSION" "$BUILD" Plugd.zip "https://github.com/lncch/Plugd/releases/download/v$VERSION/Plugd.zip" appcast.staged.xml
fi
# Disk image with an Applications shortcut, so people drag the app in like any other.
DMG=$(mktemp -d)
cp -R "$APP" "$DMG/"
ln -s /Applications "$DMG/Applications"
rm -f Plugd.dmg
hdiutil create -quiet -volname Plugd -srcfolder "$DMG" -format UDZO Plugd.dmg
rm -rf "$DMG"
if [ -n "$NOTARY" ]; then
  codesign --force --timestamp --sign "$ID" Plugd.dmg
  xcrun notarytool submit Plugd.dmg --keychain-profile plugd --wait | tee /dev/stderr | grep 'status: Accepted' >/dev/null
  xcrun stapler staple Plugd.dmg
  spctl --assess --type open --context context:primary-signature Plugd.dmg
fi
[ -n "$NOTARY" ] && echo "Next: release v$VERSION with Plugd.dmg and Plugd.zip, then run tools/publish.sh"
echo "built $(pwd)/$APP (signed: ${ID:-ad-hoc}, notarized: ${NOTARY:-no})"
