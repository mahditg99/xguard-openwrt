#!/bin/bash
# Linux/macOS/CI equivalent of build-xray.ps1.
#
# Downloads the official Xray-core release for one or more router CPUs, verifies each zip against the .dgst published
# by the Xray project and writes, into ./dist (or $2), per architecture:
#   xray-<arch>.gz          gzip -9 of the UNCOMPRESSED binary (the router streams it straight into RAM or flash)
#   xray-<arch>.gz.sha256   sha256 of the UNCOMPRESSED binary (what the router verifies)
# plus xray.version. <arch> is what `xguardctl arch` prints on the router (arm64-v8a, mips32le, arm32-v7a, ...), so a
# mirror holding these files serves every model with one source line:  https://host/path/xray-{arch}.gz
#
#   tools/build-xray.sh [vX.Y.Z|latest] [outdir]
#   ARCHES="arm64-v8a mips32le" tools/build-xray.sh v26.11.9 dist
set -eu

VERSION="${1:-latest}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${2:-$HERE/../dist}"
ARCHES="${ARCHES:-mips32le mips32 mips64 mips64le arm64-v8a arm32-v7a arm32-v6 arm32-v5 64 32 riscv64 loong64}"
mkdir -p "$OUT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ "$VERSION" = latest ]; then
	VERSION="$(curl -fsSL https://api.github.com/repos/XTLS/Xray-core/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n1)"
	[ -n "$VERSION" ] || { echo "cannot determine latest Xray-core version" >&2; exit 1; }
fi
BASE="https://github.com/XTLS/Xray-core/releases/download/$VERSION"
echo "$VERSION" > "$OUT/xray.version"

for A in $ARCHES; do
	echo "== Xray-core $VERSION linux-$A"
	curl -fsSL -o "$WORK/xray.zip" "$BASE/Xray-linux-$A.zip"
	WANT="$(curl -fsSL "$BASE/Xray-linux-$A.zip.dgst" | tr -d '\r' | sed -n 's/^SHA2-256= *\([0-9a-f]\{64\}\).*/\1/p' | head -n1)"
	[ -n "$WANT" ] || { echo "no SHA2-256 line in the .dgst file" >&2; exit 1; }
	GOT="$(sha256sum "$WORK/xray.zip" | cut -d' ' -f1)"
	[ "$GOT" = "$WANT" ] || { echo "zip checksum mismatch: $GOT != $WANT" >&2; exit 1; }
	# OpenWrt's 32-bit MIPS userland is soft-float
	MEMBER=xray
	case "$A" in mips32|mips32le) unzip -l "$WORK/xray.zip" | grep -q ' xray_softfloat$' && MEMBER=xray_softfloat;; esac
	unzip -p "$WORK/xray.zip" "$MEMBER" > "$WORK/xray"
	SHA="$(sha256sum "$WORK/xray" | cut -d' ' -f1)"
	gzip -9 -n -c "$WORK/xray" > "$OUT/xray-$A.gz"
	echo "$SHA  xray" > "$OUT/xray-$A.gz.sha256"
	echo "   binary $(du -h "$WORK/xray" | cut -f1), xray-$A.gz $(du -h "$OUT/xray-$A.gz" | cut -f1), sha256(binary) $SHA"
	rm -f "$WORK/xray" "$WORK/xray.zip"
done
