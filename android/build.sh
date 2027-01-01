#!/bin/bash
# Builds the Android app from the game in this repository.
# Tools (Ubuntu): apt install aapt apksigner zipalign dalvik-exchange android-sdk-platform-23 default-jdk
# Needs KEYSTORE (path) and KEYPASS (its password). Updates must be signed with the same key.
set -euo pipefail
cd "$(dirname "$0")"
SDK=${ANDROID_JAR:-/usr/lib/android-sdk/platforms/android-23/android.jar}
VERSION=$(grep -oE 'Tycoon \\xB7 [0-9]+\.[0-9]+' ../index.html | head -1 | grep -oE '[0-9]+\.[0-9]+$')
CODE=$(echo "$VERSION" | awk -F. '{print $1 * 100 + $2}')
rm -rf build && mkdir -p build/gen build/classes build/assets
cp ../index.html ../manifest.webmanifest ../icon-192.png ../icon-512.png build/assets/
aapt package -f -m -J build/gen -M AndroidManifest.xml -S res -A build/assets -I "$SDK" \
  --min-sdk-version 24 --target-sdk-version 34 --version-code "$CODE" --version-name "$VERSION" -F build/raw.apk
javac -nowarn -source 8 -target 8 -bootclasspath "$SDK" -d build/classes $(find src build/gen -name '*.java') 2>&1 | grep -v 'warning\|Picked up' || true
dalvik-exchange --dex --min-sdk-version=24 --output=build/classes.dex build/classes
(cd build && aapt add raw.apk classes.dex >/dev/null)
zipalign -f 4 build/raw.apk build/aligned.apk
OUT="build/pixel-hospital-$VERSION.apk"
apksigner sign --ks "$KEYSTORE" --ks-pass env:KEYPASS --min-sdk-version 24 --out "$OUT" build/aligned.apk
apksigner verify --min-sdk-version 24 "$OUT"
echo "$OUT"
