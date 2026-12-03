#!/bin/sh
set -e
cd "$(dirname "$0")"
VERSION=${VERSION:-1.0.0}
UPDATE_REPO=${UPDATE_REPO:-bstillitano/bonsai}
SIGN_ID=${SIGN_ID:--}

ARCHS="--arch arm64 --arch x86_64"
swift build -c release $ARCHS
BIN=$(swift build -c release $ARCHS --show-bin-path)
APP=Bonsai.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Bonsai" "$APP/Contents/MacOS/"

ICONSET=.build/AppIcon.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
"$APP/Contents/MacOS/Bonsai" --icon .build/icon-1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s .build/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) .build/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Bonsai</string>
<key>CFBundleDisplayName</key><string>Bonsai</string>
<key>CFBundleIdentifier</key><string>com.bstillitano.bonsai</string>
<key>CFBundleExecutable</key><string>Bonsai</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>WBUpdateRepo</key><string>$UPDATE_REPO</string>
</dict></plist>
EOF

if [ "$SIGN_ID" = "-" ]; then
  codesign --force --sign - "$APP"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
fi

mkdir -p dist
ditto -c -k --keepParent "$APP" "dist/Bonsai-$VERSION.zip"

if [ -n "$NOTARY_PROFILE" ]; then
  xcrun notarytool submit "dist/Bonsai-$VERSION.zip" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  ditto -c -k --keepParent "$APP" "dist/Bonsai-$VERSION.zip"
fi

echo "Built $(pwd)/dist/Bonsai-$VERSION.zip"
