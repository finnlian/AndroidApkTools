#!/bin/bash
# 对本地临时签名的 Flutter Release 产物生成便携包，保留原始构建结果。
set -euo pipefail
cd "$(dirname "$0")/.."
source_app="build/macos/Build/Products/Release/AndroidApkTools.app"
if [[ ! -d "$source_app" ]]; then
  echo '请先运行 flutter build macos --release。' >&2
  exit 1
fi
if ! codesign -dv --verbose=2 "$source_app" 2>&1 | grep -q '^Signature=adhoc$'; then
  echo '此脚本仅适用于本地临时签名的应用，已跳过。' >&2
  exit 1
fi

# 在副本中清理 Swift 调试符号，避免将编译机的绝对路径带入发布包。
stage="$(mktemp -d "$PWD/build/package.XXXXXX")"
app="$stage/AndroidApkTools.app"
ditto "$source_app" "$app"
strip -S "$app/Contents/MacOS/AndroidApkTools"
codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$app"
codesign --verify --deep --strict "$app"
tools="$app/Contents/Resources/tools"
for file in zipalign runtime/bin/java runtime/bin/keytool; do
  test -x "$tools/$file" || { echo "缺少可执行工具 $file" >&2; exit 1; }
done
for file in apksigner.jar walle-cli-all.jar lib64/libc++.dylib runtime/lib/modules; do
  test -s "$tools/$file" || { echo "缺少内置依赖 $file" >&2; exit 1; }
done
mkdir -p dist
archive="AndroidApkTools-macos-arm64.zip"
ditto -c -k --norsrc --keepParent "$app" "$stage/$archive"
mv "$stage/$archive" "dist/$archive"
(cd dist && shasum -a 256 "$archive" >SHA256SUMS.txt && cat SHA256SUMS.txt)
