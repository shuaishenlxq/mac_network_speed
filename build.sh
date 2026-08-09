#!/bin/bash
# NetworkSpeed 构建脚本：编译 → 组 .app → 签名 → 安装 → 默认开启自启
set -euo pipefail

APP=NetworkSpeed
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD="$SRC_DIR/build"
APP_BUNDLE="$BUILD/$APP.app"
LABEL=local.networkspeed
PLIST_PATH="$HOME/Library/LaunchAgents/$LABEL.plist"

echo "==> 清理并创建目录"
rm -rf "$BUILD"
mkdir -p "$APP_BUNDLE/Contents/MacOS"

echo "==> 编译 (swiftc -O)"
xcrun swiftc -O -whole-module-optimization \
    "$SRC_DIR"/Sources/*.swift \
    -o "$APP_BUNDLE/Contents/MacOS/$APP"

echo "==> 剥离符号"
xcrun strip -x "$APP_BUNDLE/Contents/MacOS/$APP"

echo "==> 组装 .app"
cp "$SRC_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "==> Ad-hoc 签名"
codesign --force -s - "$APP_BUNDLE" >/dev/null 2>&1

echo "==> 安装到 /Applications"
rm -rf "/Applications/$APP.app"
cp -R "$APP_BUNDLE" "/Applications/$APP.app"

echo "==> 体积:"
du -sh "$APP_BUNDLE"
ls -lh "$APP_BUNDLE/Contents/MacOS/$APP" | awk '{print "二进制: " $5}'

echo "==> 默认开启开机自启"
if [ ! -f "$PLIST_PATH" ]; then
    cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/Applications/$APP.app/Contents/MacOS/$APP</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF
    launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || echo "  (已加载或需手动注册)"
else
    echo "  已注册，跳过"
fi

echo "==> 启动应用"
open "/Applications/$APP.app"
echo "==> 完成 ✅"
