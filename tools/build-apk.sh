#!/bin/bash
# Builds xguard-<version>.apk (noarch) for OpenWrt 25.12 and later, which use apk (apk-tools 3) instead of opkg.
# The package is unsigned: install it with  apk add --allow-untrusted ./xguard-*.apk  (install.sh does that).
# apk installs every dependency from the router's package feeds.
#
#   tools/build-apk.sh <tag> [outdir]        e.g.  tools/build-apk.sh v2.0.0 release
#
# Needs `apk mkpkg` (apk-tools >= 3.0). OpenWrt's own apk binary is built without it, so when the local apk cannot
# do it this runs it in an Alpine container (docker).
set -eu

TAG="${1:?usage: build-apk.sh <tag> [outdir]}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${2:-$HERE/../release}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
. "$HERE/pkg-meta.sh"

# v2.0.0 -> 2.0.0-r1 ; v2.0.0-rc1 -> 2.0.0_rc1-r1 (apk version syntax; _rc sorts before the release)
VER="${TAG#v}"
VER="${VER/-rc/_rc}"
APKVER="${VER}-r1"
PKG="xguard-${APKVER}.apk"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
DATA="$STAGE/data"
bash "$HERE/stage-files.sh" "$TAG" "$DATA"

# OpenWrt's default_postinst / default_prerm read the file list and the conffiles from /lib/apk/packages
mkdir -p "$DATA/lib/apk/packages"
(cd "$DATA" && find . -type f ! -path './lib/apk/*' | sed 's|^\.||' | sort) > "$DATA/lib/apk/packages/xguard.list"
echo "/lib/apk/packages/xguard.list" >> "$DATA/lib/apk/packages/xguard.list"
echo "/etc/config/xguard" > "$DATA/lib/apk/packages/xguard.conffiles"
echo "/lib/apk/packages/xguard.conffiles" >> "$DATA/lib/apk/packages/xguard.list"
chmod 644 "$DATA/lib/apk/packages/"*

mkdir -p "$STAGE/scripts"
head_post='#!/bin/sh
[ "${IPKG_NO_SCRIPT}" = "1" ] && exit 0
[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0
. ${IPKG_INSTROOT}/lib/functions.sh
export root="${IPKG_INSTROOT}"
export pkgname="xguard"
default_postinst
ret=$?'
{ echo "$head_post"; cat "$HERE/pkg-postinst.sh"; echo 'exit $ret'; } > "$STAGE/scripts/post-install"
{ echo '#!/bin/sh'; echo 'export PKG_UPGRADE=1'; echo "$head_post" | sed 1d; cat "$HERE/pkg-postinst.sh"; echo 'exit $ret'; } > "$STAGE/scripts/post-upgrade"
{ cat <<'EOF'
#!/bin/sh
[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0
. ${IPKG_INSTROOT}/lib/functions.sh
export root="${IPKG_INSTROOT}"
export pkgname="xguard"
default_prerm
ret=$?
EOF
cat "$HERE/pkg-prerm.sh"; echo 'exit $ret'; } > "$STAGE/scripts/pre-deinstall"
chmod 755 "$STAGE/scripts/"*

ARGS=(mkpkg
	--info "name:xguard" --info "version:$APKVER" --info "arch:noarch" --info "license:MIT"
	--info "description:$XG_SUMMARY. $XG_DESCRIPTION"
	--info "origin:xguard" --info "maintainer:xguard contributors"
	--info "depends:$XG_DEPENDS"
	--script "post-install:/stage/scripts/post-install" --script "post-upgrade:/stage/scripts/post-upgrade"
	--script "pre-deinstall:/stage/scripts/pre-deinstall"
	--files /stage/data --output "/out/$PKG")

if command -v apk >/dev/null 2>&1 && apk mkpkg --help 2>&1 | grep -q -- '--files'; then
	# local apk-tools 3: same arguments, local paths
	mkdir -p /tmp/xg-apk-out
	ln -sfn "$STAGE" /tmp/xg-apk-stage
	A=()
	for a in "${ARGS[@]}"; do a="${a//\/stage/\/tmp\/xg-apk-stage}"; A+=("${a//\/out/$OUT}"); done
	apk "${A[@]}"
	rm -f /tmp/xg-apk-stage
else
	command -v docker >/dev/null 2>&1 || { echo "needs apk-tools 3 (apk mkpkg) or docker" >&2; exit 1; }
	# MSYS_NO_PATHCONV: keep the container paths as they are under Git Bash on Windows
	hostpath() { (cd "$1" && { pwd -W 2>/dev/null || pwd; }); }	# Windows paths for Docker Desktop under Git Bash
	MSYS_NO_PATHCONV=1 docker run --rm -v "$(hostpath "$STAGE"):/stage" -v "$(hostpath "$OUT"):/out" alpine:3.23 apk "${ARGS[@]}"
fi

echo "built $OUT/$PKG ($(du -h "$OUT/$PKG" | cut -f1))"
