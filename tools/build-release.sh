#!/bin/bash
# Builds everything that goes into a GitHub release into ./release (used by the release workflow; also fine to run by
# hand on Linux, or under Git Bash on Windows with Docker for the apk):
#   xguard_<ver>-1_all.ipk     OpenWrt 22.03 / 23.05 / 24.10 (opkg)
#   xguard-<ver>-r1.apk        OpenWrt 25.12 and later (apk)
#   install.sh                 runs on the router: picks the right package, installs dependencies, fetches xray
#   xray-<arch>.gz (+.sha256)  official Xray-core per CPU (10-13 MB each), separate on purpose: the package itself is
#                              ~130 KB and the same for every CPU. For mirrors, tools/push-xray.ps1 and offline installs.
#                              (XRAY=0 skips them)
#
#   tools/build-release.sh <tag> [owner/repo]        e.g.  tools/build-release.sh v3.0.0 me/xguard-openwrt
#   XRAY_VERSION=v26.11.9 tools/build-release.sh v3.0.0
set -eu

TAG="${1:?usage: build-release.sh <tag> [owner/repo]}"
REPO="${2:-${GITHUB_REPOSITORY:-OWNER/REPO}}"
XRAY_VERSION="${XRAY_VERSION:-v26.11.9}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/release"

rm -rf "$OUT"
mkdir -p "$OUT"

echo "== packages"
bash "$HERE/build-ipk.sh" "$TAG" "$OUT"
bash "$HERE/build-apk.sh" "$TAG" "$OUT"

echo "== installer"
sed -e "s|@REPO@|$REPO|g" -e "s|@TAG@|$TAG|g" "$HERE/install.sh" > "$OUT/install.sh"
chmod 755 "$OUT/install.sh"

if [ "${XRAY:-1}" = 1 ]; then
	echo "== xray-core $XRAY_VERSION"
	ARCHES="${ARCHES:-mips32le mips32 mips64 mips64le arm64-v8a arm32-v7a arm32-v6 arm32-v5 64 32 riscv64 loong64}"
	ARCHES="$ARCHES" bash "$HERE/build-xray.sh" "$XRAY_VERSION" "$OUT"
fi

(cd "$OUT" && sha256sum xguard* install.sh $(ls xray-* xray.version 2>/dev/null) > SHA256SUMS)
echo "== release assets:"
ls -l "$OUT"
