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
# 以最终副本为准，防止复用旧资源时跳过准备阶段的工具与许可校验。
manifest="$PWD/scripts/tools.sha256"
(cd "$tools" && shasum -a 256 -c "$manifest")
assets="$app/Contents/Frameworks/App.framework/Resources/flutter_assets"
for file in THIRD_PARTY_NOTICES.md licenses/*.txt; do
  cmp "$file" "$assets/$file" || { echo "随包许可缺失或与源码不一致 $file" >&2; exit 1; }
done
test -s "$assets/NOTICES.Z"
grep -q 'Copyright (c) 2008 JSON.org' "$assets/licenses/JSON-20080701-LICENSE.txt"
for file in runtime/lib/modules runtime/legal/java.base/{LICENSE,ADDITIONAL_LICENSE_INFO,ASSEMBLY_EXCEPTION}; do
  test -s "$tools/$file" || { echo "缺少内置依赖 $file" >&2; exit 1; }
done
mkdir -p dist
archive="AndroidApkTools-macos-arm64.zip"
ditto -c -k --norsrc --keepParent "$app" "$stage/$archive"
mv "$stage/$archive" "dist/$archive"
(cd dist && shasum -a 256 "$archive" >SHA256SUMS.txt && cat SHA256SUMS.txt)
