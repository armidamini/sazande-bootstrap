#!/usr/bin/env bash
# Mirrors lzhiyong/android-sdk-tools (static aapt2/aapt/zipalign/aidl/adb per ABI) next to the bootstrap,
# so the manifest can pin them by SHA-256.
set -euo pipefail
TAG="${NATIVE_TOOLS_VERSION:-35.0.2}"; OUT="${OUT:-$PWD/out}"; mkdir -p "$OUT"
for pair in aarch64:aarch64 arm:arm x86_64:x86_64; do
  ours=${pair%%:*}; theirs=${pair##*:}
  curl -fL -o "$OUT/android-sdk-tools-$ours.zip" \
    "https://github.com/lzhiyong/android-sdk-tools/releases/download/$TAG/android-sdk-tools-static-$theirs.zip"
done
