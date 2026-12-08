#!/usr/bin/env bash
# Rebuilds the Termux bootstrap and the packages Sazande Studio needs, for the prefix
# /data/data/ir.sazande.studio/files/usr, then writes an apt repository + manifest.json.
# Upstream Termux binaries hardcode /data/data/com.termux and cannot be relocated reliably.
# Requires: docker, git, ~30 GB disk, several hours on first run.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

APP_PACKAGE="${APP_PACKAGE:-ir.sazande.studio}"
ARCHS="${ARCHS:-aarch64}"
PACKAGES="${PACKAGES:-openjdk-17 git termux-exec android-tools}"
OUT="${OUT:-$PWD/out}"
BASE_URL="${BASE_URL:?set BASE_URL to the public URL where out/ will be served, e.g. https://github.com/<you>/sazande-bootstrap/releases/download/v1}"
REF="${TERMUX_PACKAGES_REF:-master}"

mkdir -p "$OUT"
[ -d termux-packages ] || git clone --depth 1 --branch "$REF" https://github.com/termux/termux-packages.git
cd termux-packages

# Point every build at our package name (this changes TERMUX_PREFIX for all packages).
sed -i "s|^TERMUX_APP__PACKAGE_NAME=.*|TERMUX_APP__PACKAGE_NAME=\"$APP_PACKAGE\"|" scripts/properties.sh
grep -q "^TERMUX_APP__PACKAGE_NAME=\"$APP_PACKAGE\"" scripts/properties.sh

for arch in $ARCHS; do
  # build-bootstraps.sh compiles every bootstrap package from source for our prefix.
  ./scripts/run-docker.sh ./scripts/build-bootstraps.sh --architectures "$arch"
  ./scripts/run-docker.sh ./build-package.sh -a "$arch" $PACKAGES
  mv "bootstrap-$arch.zip" "$OUT/"
done

mkdir -p "$OUT/apt/pool"
cp output/*.deb "$OUT/apt/pool/"
cd "$OUT"
python3 "$SCRIPT_DIR/make_repo.py" --base-url "$BASE_URL" --out "$OUT" --archs $ARCHS
echo "Done. Publish $OUT at $BASE_URL and set sazande.bootstrapManifestUrl=$BASE_URL/manifest.json"
