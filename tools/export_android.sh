#!/bin/bash
## Android 导出 + 签名（Godot headless 导出不会自动签名，必须用 apksigner 补签）
set -e
cd "$(dirname "$0")/.."
GODOT="/Users/zzy/Desktop/桌面/不常用/Godot.app/Contents/MacOS/Godot"
JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
SDK_BT="/Users/zzy/android-sdk/build-tools/36.1.0"
KS="$HOME/android-sdk/debug.keystore"

export JAVA_HOME="$JBR"
"$GODOT" --headless --export-debug "Android" build/UnlimitedBrawl.apk
"$SDK_BT/apksigner" sign --ks "$KS" --ks-pass pass:android --ks-key-alias androiddebugkey --key-pass pass:android \
	--out build/UnlimitedBrawl_signed.apk build/UnlimitedBrawl.apk
mv build/UnlimitedBrawl_signed.apk build/UnlimitedBrawl.apk
"$SDK_BT/apksigner" verify build/UnlimitedBrawl.apk > /dev/null 2>&1 && echo "SIGNED OK: build/UnlimitedBrawl.apk"
