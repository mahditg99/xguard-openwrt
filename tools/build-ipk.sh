#!/bin/bash
# Builds xguard_<version>_all.ipk (architecture independent: shell + ucode + html only) without the OpenWrt SDK,
# for the routers that use opkg: OpenWrt 22.03, 23.05 and 24.10. (25.12 and later use apk: tools/build-apk.sh.)
# opkg installs every dependency from the router's package feeds (run `opkg update` first, or use install.sh,
# which also swaps dnsmasq for dnsmasq-full).
#
#   tools/build-ipk.sh <tag> [outdir]        e.g.  tools/build-ipk.sh v2.0.1 release
#
# Needs: bash, GNU tar, gzip, find, du.
set -eu

TAG="${1:?usage: build-ipk.sh <tag> [outdir]}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${2:-$HERE/../release}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
. "$HERE/pkg-meta.sh"

# v2.0.1 -> 2.0.1 ; v2.0.1-rc1 -> 2.0.1~rc1 (opkg sorts '~' before the final release)
VER="${TAG#v}"
VER="${VER/-rc/~rc}"
REL=1
PKG="xguard_${VER}-${REL}_all.ipk"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
DATA="$STAGE/data"
CTRL="$STAGE/control"
mkdir -p "$CTRL"
bash "$HERE/stage-files.sh" "$TAG" "$DATA"

SIZE="$(du -sb "$DATA" | cut -f1)"

cat > "$CTRL/control" <<EOF
Package: xguard
Version: ${VER}-${REL}
Depends: $(echo "$XG_DEPENDS" | sed 's/ /, /g')
Section: net
Maintainer: xguard contributors
Architecture: all
Installed-Size: ${SIZE}
Description: $XG_SUMMARY
 $XG_DESCRIPTION
EOF

echo "/etc/config/xguard" > "$CTRL/conffiles"

cat > "$CTRL/postinst" <<'EOF'
#!/bin/sh
[ "${IPKG_NO_SCRIPT}" = "1" ] && exit 0
[ -s "${IPKG_INSTROOT}/lib/functions.sh" ] || exit 0
. "${IPKG_INSTROOT}/lib/functions.sh"
default_postinst "$0" "$@"
ret=$?
EOF
cat "$HERE/pkg-postinst.sh" >> "$CTRL/postinst"
echo 'exit $ret' >> "$CTRL/postinst"

cat > "$CTRL/prerm" <<'EOF'
#!/bin/sh
[ -s "${IPKG_INSTROOT}/lib/functions.sh" ] || exit 0
. "${IPKG_INSTROOT}/lib/functions.sh"
default_prerm "$0" "$@"
ret=$?
EOF
cat "$HERE/pkg-prerm.sh" >> "$CTRL/prerm"
echo 'exit $ret' >> "$CTRL/prerm"
chmod 755 "$CTRL/postinst" "$CTRL/prerm"

TAROPTS=(--owner=0 --group=0 --numeric-owner)
(cd "$DATA" && tar "${TAROPTS[@]}" -cf - . | gzip -9n > "$STAGE/data.tar.gz")
(cd "$CTRL" && tar "${TAROPTS[@]}" -cf - . | gzip -9n > "$STAGE/control.tar.gz")
echo "2.0" > "$STAGE/debian-binary"
(cd "$STAGE" && tar "${TAROPTS[@]}" -cf - ./debian-binary ./data.tar.gz ./control.tar.gz | gzip -9n > "$OUT/$PKG")

echo "built $OUT/$PKG ($(du -h "$OUT/$PKG" | cut -f1), installed size ${SIZE} bytes)"
