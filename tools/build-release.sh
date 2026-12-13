#!/bin/bash
# Builds everything that goes into a GitHub release into ./release (used by the release workflow; also fine to run by
# hand on Linux, or under Git Bash on Windows with Docker for the apk):
#   xguard_<ver>-1_all.ipk     OpenWrt 22.03 / 23.05 / 24.10 (opkg)
#   xguard-<ver>-r1.apk        OpenWrt 25.12 and later (apk)
#   install.sh                 runs on the router: picks the right package, installs dependencies, fetches xray
#   xray-<arch>.gz (+.sha256)  official Xray-core per CPU, for mirrors and tools/push-xray.ps1
#   xguard-<tag>-<arch>.tar.gz one bundle per CPU: both packages + install.sh + that CPU's xray, so a router that cannot
#                              reach GitHub installs completely from files copied over from a PC
#   (XRAY=0 skips the last two)
#
#   tools/build-release.sh <tag> [owner/repo]        e.g.  tools/build-release.sh v2.0.0 me/xguard-openwrt
#   XRAY_VERSION=v26.11.9 tools/build-release.sh v2.0.0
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

	echo "== per-CPU bundles"
	STAGE="$OUT/bundles.tmp"
	mkdir -p "$STAGE"
	for A in $ARCHES; do
		D="$STAGE/xguard-$TAG-$A"
		mkdir -p "$D"
		cp "$OUT"/xguard_*.ipk "$OUT"/xguard-*.apk "$OUT/install.sh" "$OUT/xray-$A.gz" "$OUT/xray-$A.gz.sha256" "$D/"
		cat > "$D/README.txt" <<EOF
xguard $TAG for routers whose CPU needs the Xray-core build "$A" (Xray-core $XRAY_VERSION).

Copy this directory to the router and run, as root:   sh install.sh
It installs the right package (.ipk on OpenWrt 22.03-24.10, .apk on 25.12+) with its dependencies from the router's
package feeds and puts the xray from this bundle in place (no GitHub access needed on the router).
Options: --storage ram|flash|system   --keep-dnsmasq        Guide: https://github.com/$REPO/blob/$TAG/docs/INSTALL.md
EOF
		tar -C "$STAGE" --owner=0 --group=0 -czf "$OUT/xguard-$TAG-$A.tar.gz" "xguard-$TAG-$A"
	done
	rm -r "$OUT/bundles.tmp"
fi

(cd "$OUT" && sha256sum xguard* install.sh $(ls xray-* xray.version 2>/dev/null) > SHA256SUMS)
echo "== release assets:"
ls -l "$OUT"
