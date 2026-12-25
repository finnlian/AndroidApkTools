#!/bin/bash
# 从开发者指定的 macOS Build Tools 35.0.0 目录和 arm64 JDK 17 根目录准备内置工具。
# 可选的第三个参数为本地 Walle 1.1.6 官方发布包，省略时从上游下载。
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
  echo "用法：$0 <Build Tools 35.0.0 目录> <JDK 17 Home> [walle-cli-all.jar]" >&2
  exit 2
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
tools="$root/Resources/tools"
android="$1"
jdk="$2"

if [[ -e "$tools" || -L "$tools" ]]; then
  echo "已存在 $tools，请先备份并移走原目录。" >&2
  exit 1
fi
if [[ ! -x "$jdk/bin/jlink" ]] || ! grep -q '^JAVA_VERSION="17\.' "$jdk/release" ||
   ! /usr/bin/lipo "$jdk/bin/java" -verify_arch arm64; then
  echo '请指定包含 jlink 的 macOS arm64 JDK 17 根目录。' >&2
  exit 1
fi
if ! grep -q '^Pkg.Revision=35\.0\.0$' "$android/source.properties"; then
  echo '请指定 Android SDK Build Tools 35.0.0 目录。' >&2
  exit 1
fi

# 在工程内的临时目录组装，校验成功后再移入 Xcode 资源目录。
mkdir -p "$root/build" "$root/Resources"
stage="$(mktemp -d "$root/build/tools.XXXXXX")"
mkdir "$stage/lib64"
cp "$android/zipalign" "$android/lib/apksigner.jar" "$android/NOTICE.txt" "$stage/"
cp "$android/lib64/libc++.dylib" "$stage/lib64/"
if [[ $# -eq 3 ]]; then
  cp "$3" "$stage/walle-cli-all.jar"
else
  curl -fsSL --retry 2 https://github.com/Meituan-Dianping/walle/releases/download/v1.1.6/walle-cli-all.jar -o "$stage/walle-cli-all.jar"
fi
(
  cd "$stage"
  shasum -a 256 -c <<'HASHES'
e655c5284ee1fc2916ccca2ed3217c4be227a8284fdb9218308c9cf431ef222c  walle-cli-all.jar
00ef9948f843fe395d2440ae3ef41405b8040a6d5d46493bd1902ac0ee6deae7  apksigner.jar
ea862f622391afb05568179f5dbe941a6ecbc19238e9819d14747296190e8a44  zipalign
69b917311a74be27d934c5d6b4341466c017dd2c1aa961940bf5791a7dbc95c2  lib64/libc++.dylib
HASHES
)
"$jdk/bin/jlink" \
  --add-modules java.base,java.sql,jdk.crypto.ec,jdk.charsets,jdk.unsupported,jdk.zipfs \
  --strip-debug --no-header-files --no-man-pages --compress=2 \
  --output "$stage/runtime"
"$stage/runtime/bin/java" -jar "$stage/apksigner.jar" version
mv "$stage" "$tools"
echo "内置工具已准备好：$tools"
