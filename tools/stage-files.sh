#!/bin/bash
# Copies the package payload (files/) into <dir>, stamped with the release tag, with the right modes.
# Shared by build-ipk.sh and build-apk.sh.
#
#   tools/stage-files.sh <tag> <dir>
set -eu

TAG="${1:?usage: stage-files.sh <tag> <dir>}"
DATA="${2:?usage: stage-files.sh <tag> <dir>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"

mkdir -p "$DATA"
cp -r "$ROOT/files/." "$DATA/"
echo "xguard $TAG" > "$DATA/etc/xguard.version"
# lets the web UI notice that the router now serves a newer page than the one cached in the browser
sed -i "s/__BUILD__/$TAG/" "$DATA/www/xguard/index.html"

find "$DATA" -type d -exec chmod 755 {} +
find "$DATA" -type f -exec chmod 644 {} +
chmod 755 "$DATA/etc/init.d/xguard" "$DATA/etc/uci-defaults/90-xguard" "$DATA/usr/sbin/xguardd" \
          "$DATA/usr/sbin/xguardctl" "$DATA/usr/sbin/xguardacct" "$DATA/usr/libexec/xguard/fetch" "$DATA/usr/libexec/xguard/update"
chmod 600 "$DATA/etc/config/xguard"
