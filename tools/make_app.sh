#!/bin/bash
## 打包 无限制全员格斗.app：pck + Godot 模板
## 用法: bash tools/make_app.sh
set -e

GODOT_APP="/Users/zzy/Desktop/桌面/不常用/Godot.app"
PROJ_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="无限制全员格斗"
OUT_APP="$PROJ_DIR/build/$APP_NAME.app"

# 1. 导出 pck
cd "$PROJ_DIR"
"$GODOT_APP/Contents/MacOS/Godot" --headless --path . --export-pack macOS build/brawl.pck

# 2. 组装 .app（复制 Godot 本体作为运行时）
rm -rf "$OUT_APP"
cp -R "$GODOT_APP" "$OUT_APP"
EXEC_NAME="UnlimitedBrawl"
mv "$OUT_APP/Contents/MacOS/Godot" "$OUT_APP/Contents/MacOS/$EXEC_NAME"

# 3. Info.plist 与 pck
PLIST="$OUT_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $EXEC_NAME" "$PLIST" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $APP_NAME" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" "$PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.zzy.unlimitedbrawl" "$PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 1.8" "$PLIST" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string 1.8" "$PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion 8" "$PLIST" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 8" "$PLIST" 2>/dev/null || true

rm -rf "$OUT_APP/Contents/Resources/.godot" 2>/dev/null || true
cp build/brawl.pck "$OUT_APP/Contents/MacOS/UnlimitedBrawl.pck"
# 关键：pck 必须与可执行文件同名，Godot 启动时才会自动加载；否则弹工程管理器

# 3.5 应用图标（奶蛙 VS 牢大）
cp "$PROJ_DIR/assets/icon/icon.icns" "$OUT_APP/Contents/Resources/brawl.icns"
/usr/libexec/PlistBuddy -c "Set :CFBundleIconFile brawl" "$PLIST" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string brawl" "$PLIST" 2>/dev/null || true

# 4. 清理编辑器资源（可选保留）
echo "DONE: $OUT_APP"

# 5. 重新 ad-hoc 签名（改过 plist/可执行名，必须重签否则 Gatekeeper 拒开）
codesign --force --deep --sign - "$OUT_APP"
echo "SIGNED: $OUT_APP"
