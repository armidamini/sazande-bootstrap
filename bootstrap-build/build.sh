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
mkdir -p output
# The builder container's AppArmor profile only allows writes under termux-packages/output/,
# so build-bootstraps.sh must drop the finished zip there instead of the checkout root.
sed -i 's|mv -f "${BOOTSTRAP_TMPDIR}/bootstrap-${1}.zip" "$TERMUX_PACKAGES_DIRECTORY/"|mv -f "${BOOTSTRAP_TMPDIR}/bootstrap-${1}.zip" "$TERMUX_PACKAGES_DIRECTORY/output/"|' scripts/build-bootstraps.sh
grep -q 'bootstrap-${1}.zip" "$TERMUX_PACKAGES_DIRECTORY/output/"' scripts/build-bootstraps.sh || { echo "build-bootstraps patch failed" >&2; exit 1; }

# Point every build at our package name (this changes TERMUX_PREFIX for all packages).
sed -i "s|^TERMUX_APP__PACKAGE_NAME=.*|TERMUX_APP__PACKAGE_NAME=\"$APP_PACKAGE\"|" scripts/properties.sh
grep -q "^TERMUX_APP__PACKAGE_NAME=\"$APP_PACKAGE\"" scripts/properties.sh

# nano-editor.org times out from CI runners; GNU's mirror serves the identical tarball (same SHA-256).
sed -i 's|^TERMUX_PKG_SRCURL="https://nano-editor.org/dist/latest/|TERMUX_PKG_SRCURL="https://ftp.gnu.org/gnu/nano/|' packages/nano/build.sh

# A development JDK needs no sound output: alsa-plugins pulls in pulseaudio, which fails to
# configure without -i (libsndfile is not found). Keep alsa-lib headers for the JDK build only.
sed -i 's|, alsa-plugins"|"|' packages/openjdk-17/build.sh
grep -q 'alsa-plugins' packages/openjdk-17/build.sh && { echo "openjdk-17 patch failed" >&2; exit 1; } || true

# Upstream source hosts are sometimes slow; already-built packages are skipped on a retry.
retry() { local n; for n in 1 2 3; do "$@" && return 0; echo "[retry] attempt $n failed: $*" >&2; sleep 60; done; return 1; }

for arch in $ARCHS; do
  # build-bootstraps.sh compiles every bootstrap package from source for our prefix.
  retry ./scripts/run-docker.sh ./scripts/build-bootstraps.sh --architectures "$arch"
  retry ./scripts/run-docker.sh ./build-package.sh -a "$arch" $PACKAGES
  [ -s "output/bootstrap-$arch.zip" ] || { echo "bootstrap-$arch.zip was not produced" >&2; exit 1; }
  mv "output/bootstrap-$arch.zip" "$OUT/"
done

mkdir -p "$OUT/apt/pool"
cp output/*.deb "$OUT/apt/pool/"
cd "$OUT"
python3 "$SCRIPT_DIR/make_repo.py" --base-url "$BASE_URL" --out "$OUT" --archs $ARCHS
echo "Done. Publish $OUT at $BASE_URL and set sazande.bootstrapManifestUrl=$BASE_URL/manifest.json"
