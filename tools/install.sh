#!/bin/sh
# xguard installer - run ON the router (OpenWrt 22.03 or newer, any model):
#
#   sh install.sh [options] [package-file]
#   wget -O - https://github.com/@REPO@/releases/latest/download/install.sh | sh
#   wget -O - https://github.com/@REPO@/releases/latest/download/install.sh | sh -s -- --storage flash
#
# It installs the xguard package with its dependencies from the router's own package feeds (opkg on 22.03-24.10,
# apk on 25.12+), replaces dnsmasq by dnsmasq-full (keeping /etc/config/dhcp), and downloads the xray-core build for
# this router's CPU. Nothing is enabled: open http://<router>/xguard/ afterwards.
#
# Options:
#   --storage ram|flash|system   where xray lives (default: ram, or what an earlier install chose)
#   --no-xray                    do not download xray now (xguard downloads it when you enable it)
#   --keep-dnsmasq               do not replace dnsmasq by dnsmasq-full (exempted domains then switch to the
#                                direct path a few seconds late; see docs)
#   --with-ssh                   accepted and ignored: the SSH client (openssh-client, openssh-keygen, sshpass) is
#                                now a dependency of the package and always installed
#   --url <base>                 where to download the package from (default: this release on GitHub)
#   package-file                 a local xguard_*.ipk / xguard-*.apk (default: next to this script, else download)
#
# Offline: put install.sh, the package and xray-<arch>.gz (+ .sha256) of your router's CPU into one directory on the
# router; that xray is then installed instead of downloading one. The package is small (~130 KB); xray is the big part
# (10-13 MB) and is the only file that depends on the CPU.

REPO='@REPO@'
TAG='@TAG@'
STORAGE=
XRAY=1
SWAP=1
BASE=
PKGFILE=

# GitHub's download address (github.com/.../releases/download/...) answers with a redirect whose headers are several KB
# long, and OpenWrt's uclient-fetch (also `wget` there) stalls on HTTPS answers with headers of about 5 KB and more.
# So the package is taken through GitHub's API (short answers); the plain address stays as the fallback.
# (The same functions live in the package as /usr/lib/xguard/ghlib.sh.)
gh_dl() {
	local url="$1" out="$2" hdr="$3"
	rm -f "$out"
	if command -v uclient-fetch >/dev/null 2>&1; then
		uclient-fetch -q -T 60 -U xguard-install ${hdr:+--header="$hdr"} -O "$out" "$url" 2>/dev/null
		[ -s "$out" ] && return 0
		rm -f "$out"
	fi
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL -m 60 -A xguard-install ${hdr:+-H "$hdr"} -o "$out" "$url" 2>/dev/null
		[ -s "$out" ] && return 0
		rm -f "$out"
	fi
	if wget --version 2>&1 | grep -q 'GNU Wget'; then
		wget -q -T 60 -U xguard-install ${hdr:+--header="$hdr"} -O "$out" "$url" 2>/dev/null
		[ -s "$out" ] && return 0
		rm -f "$out"
	fi
	return 1
}
gh_asset_url() {
	tr '{},' '\n\n\n' < "$1" | awk -v want="$2" '
		/"url": *"https:\/\/api\.github\.com\/repos\/[^"]*\/releases\/assets\/[0-9]+"/ { if (match($0, /https:[^"]*/)) u = substr($0, RSTART, RLENGTH) }
		/"name": *"[^"]*"/ { if (match($0, /"name": *"[^"]*"/)) { s = substr($0, RSTART, RLENGTH); sub(/^"name": *"/, "", s); sub(/"$/, "", s)
			if (s == want && u != "") { print u; exit } } }'
}

say() { echo "xguard-install: $*"; }
die() { echo "xguard-install: ERROR: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
	case "$1" in
	--storage) STORAGE="$2"; shift 2;;
	--storage=*) STORAGE="${1#*=}"; shift;;
	--no-xray) XRAY=0; shift;;
	--keep-dnsmasq) SWAP=0; shift;;
	--with-ssh) shift;;
	--url) BASE="$2"; shift 2;;
	--url=*) BASE="${1#*=}"; shift;;
	-h|--help) sed -n '2,20p' "$0" 2>/dev/null; exit 0;;
	-*) die "unknown option $1";;
	*) PKGFILE="$1"; shift;;
	esac
done
case "$STORAGE" in ''|ram|flash|system) ;; *) die "--storage must be ram, flash or system";; esac

# ---------------------------------------------------------------- checks

[ "$(id -u 2>/dev/null)" = 0 ] || die "run as root"
[ -f /etc/openwrt_release ] || die "this is not OpenWrt"
. /etc/openwrt_release
REL="${DISTRIB_RELEASE:-?}"
case "$REL" in
	SNAPSHOT*|snapshot*) ;;
	*)
		MAJ=${REL%%.*}; MIN=${REL#*.}; MIN=${MIN%%.*}; MIN=${MIN%%-*}
		case "$MAJ$MIN" in *[!0-9]*|'') die "cannot read the OpenWrt version ($REL)";; esac
		if [ "$MAJ" -lt 22 ] || { [ "$MAJ" -eq 22 ] && [ "$MIN" -lt 3 ]; }; then
			die "OpenWrt $REL is too old. xguard needs OpenWrt 22.03 or newer (it is built on ucode and firewall4, which 21.02 and older do not have)."
		fi
		;;
esac
say "OpenWrt $REL on $(cat /tmp/sysinfo/model 2>/dev/null || echo "this router") ($DISTRIB_ARCH)"

if command -v apk >/dev/null 2>&1 && [ -d /etc/apk ]; then PM=apk; EXT=apk
elif command -v opkg >/dev/null 2>&1; then PM=opkg; EXT=ipk
else die "neither opkg nor apk found"; fi

for p in passwall passwall2 openclash homeproxy; do
	if [ "$(uci -q get $p.@global[0].enabled 2>/dev/null || uci -q get $p.config.enabled 2>/dev/null)" = 1 ]; then
		say "WARNING: $p is enabled. Two transparent proxies fight over DNS and the firewall: disable $p before enabling xguard."
	fi
done

free_kb() { df -k "$1" 2>/dev/null | awk 'NR > 1 { v = $(NF - 2) } END { print v + 0 }'; }
FREE=$(free_kb /overlay); [ "$FREE" -gt 0 ] || FREE=$(free_kb /)
[ "$FREE" -lt 6144 ] && say "WARNING: only ${FREE} kB free flash; the dependencies need about 2-6 MB."

# ---------------------------------------------------------------- package file

HERE=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
if [ -z "$PKGFILE" ] && [ -n "$HERE" ]; then
	PKGFILE=$(ls "$HERE"/xguard[-_]*."$EXT" 2>/dev/null | tail -n1)
fi
if [ -z "$PKGFILE" ]; then
	case "$REPO" in
	@*)
		# the script came straight from the repository (raw.githubusercontent.com/<repo>/main/tools/install.sh), not from a
		# release: use the project's repository and its latest release
		REPO=mahditg99/xguard-openwrt
		gh_dl "https://api.github.com/repos/$REPO/releases/latest" /tmp/xguard-release.json || die "cannot ask GitHub for the latest release: download the package on a computer and run: sh install.sh ./xguard_*.$EXT"
		TAG=$(sed -n 's/^[ 	]*"tag_name": *"\([^"]*\)".*/\1/p' /tmp/xguard-release.json | head -n1)
		rm -f /tmp/xguard-release.json
		[ -n "$TAG" ] || die "no release found in $REPO"
		say "latest release: $TAG"
		;;
	esac
	V="${TAG#v}"
	if [ $PM = apk ]; then N="xguard-$(echo "$V" | sed 's/-rc/_rc/')-r1.apk"; else N="xguard_$(echo "$V" | sed 's/-rc/~rc/')-1_all.ipk"; fi
	PKGFILE=/tmp/$N
	if [ -z "$BASE" ]; then
		# through the API first
		say "downloading $N from GitHub ($REPO $TAG)"
		if gh_dl "https://api.github.com/repos/$REPO/releases/tags/$TAG" /tmp/xguard-release.json; then
			AU=$(gh_asset_url /tmp/xguard-release.json "$N")
			rm -f /tmp/xguard-release.json
			[ -n "$AU" ] && gh_dl "$AU" "$PKGFILE" "Accept: application/octet-stream" || rm -f "$PKGFILE"
		fi
		BASE="https://github.com/$REPO/releases/download/$TAG"
	fi
	if [ ! -s "$PKGFILE" ]; then
		say "downloading $BASE/$N"
		gh_dl "$BASE/$N" "$PKGFILE" || die "download failed: $BASE/$N (download the package on a computer and run: sh install.sh ./$N)"
	fi
fi
[ -s "$PKGFILE" ] || die "package file $PKGFILE not found"

# ---------------------------------------------------------------- package lists

say "updating package lists ($PM)"
if [ $PM = apk ]; then apk update >/dev/null || die "apk update failed (is the router online?)"
else opkg update >/dev/null || die "opkg update failed (is the router online?)"; fi

installed() {
	if [ $PM = apk ]; then apk info -e "$1" >/dev/null 2>&1
	else opkg list-installed "$1" 2>/dev/null | grep -q "^$1 "; fi
}

# ---------------------------------------------------------------- dnsmasq -> dnsmasq-full
# Both own the same files, so the plain one has to go first. Everything needed is downloaded BEFORE dnsmasq is removed
# (without it the router itself cannot resolve names), and /etc/config/dhcp is put back exactly as it was.

if [ $SWAP = 1 ] && installed dnsmasq && ! installed dnsmasq-full; then
	say "replacing dnsmasq by dnsmasq-full"
	D=/tmp/xguard-dnsmasq; rm -rf $D; mkdir -p $D
	cp /etc/config/dhcp $D/dhcp
	ok=0
	if [ $PM = apk ]; then
		# apk replaces dnsmasq by dnsmasq-full in one transaction (nothing to download first)
		apk add dnsmasq-full >/dev/null 2>&1 && installed dnsmasq-full && ok=1
	else
		if (cd $D && opkg download dnsmasq-full >/dev/null 2>&1 && opkg download dnsmasq >/dev/null 2>&1); then
			opkg remove dnsmasq >/dev/null 2>&1
			if opkg install $D/dnsmasq-full_*.ipk >/dev/null 2>&1; then ok=1
			else opkg install $D/dnsmasq_*.ipk >/dev/null 2>&1; fi
		fi
	fi
	cmp -s $D/dhcp /etc/config/dhcp || cp $D/dhcp /etc/config/dhcp
	/etc/init.d/dnsmasq enable >/dev/null 2>&1
	/etc/init.d/dnsmasq restart >/dev/null 2>&1
	rm -rf $D
	[ $ok = 1 ] && say "dnsmasq-full installed" || say "WARNING: could not install dnsmasq-full, keeping dnsmasq (xguard still works)"
fi

# ---------------------------------------------------------------- xguard + dependencies

say "installing $(basename "$PKGFILE") and its dependencies"
if [ $PM = apk ]; then
	apk add --allow-untrusted "$PKGFILE" || die "apk add failed (see the messages above)"
else
	NEWV=$(tar -xzOf "$PKGFILE" ./control.tar.gz 2>/dev/null | tar -xzOf - ./control 2>/dev/null | sed -n 's/^Version: //p')
	OLDV=$(opkg list-installed xguard 2>/dev/null | awk '{ print $3 }')
	if [ -n "$NEWV" ] && [ "$NEWV" = "$OLDV" ]; then
		# the same version again: opkg would skip its files, and a forced reinstall runs the removal scripts (drops the
		# kill-switch, deletes the downloaded xray). Refresh the files in place instead; the configuration stays.
		say "xguard $NEWV is already installed: refreshing its files"
		# only the dependencies that are missing: "opkg install" of an installed package upgrades it when the feed
		# has a newer one, and upgrading ucode/rpcd/uhttpd without their libraries (libucode...) breaks LuCI
		MISSING=
		for p in $(tar -xzOf "$PKGFILE" ./control.tar.gz | tar -xzOf - ./control | sed -n 's/^Depends: //p' | tr -d ','); do
			[ -n "$(opkg list-installed "$p" 2>/dev/null)" ] || MISSING="$MISSING $p"
		done
		[ -z "$MISSING" ] || opkg install $MISSING >/dev/null 2>&1
		X=/tmp/xguard-pkg; rm -rf $X; mkdir -p $X
		tar -xzOf "$PKGFILE" ./data.tar.gz | tar -xzf - -C $X || die "cannot unpack $PKGFILE"
		rm -f $X/etc/config/xguard
		cp -a $X/. / && rm -rf $X
		/etc/init.d/rpcd restart >/dev/null 2>&1
		/etc/init.d/xguard restart >/dev/null 2>&1
	else
		opkg install "$PKGFILE" || die "opkg install failed (see the messages above)"
	fi
fi
[ -x /usr/sbin/xguardctl ] || die "xguard is not installed"

# the SSH client comes with the package (dependency); say so when it is not usable, e.g. a feed without it
ssh -V 2>&1 | grep -q OpenSSH && command -v sshpass >/dev/null 2>&1 && command -v ssh-keygen >/dev/null 2>&1 \
	|| say "WARNING: the OpenSSH client / sshpass is missing: SSH-tunnel nodes will not start (opkg install openssh-client openssh-keygen sshpass / apk add ...)"

if [ -n "$STORAGE" ]; then
	uci set xguard.main.xray_storage="$STORAGE"
	uci commit xguard
fi

# ---------------------------------------------------------------- xray

if [ $XRAY = 1 ]; then
	S=$(ucode /usr/lib/xguard/gen.uc storage 2>/dev/null)
	if [ "$S" = system ]; then
		B=$(ucode /usr/lib/xguard/gen.uc xraybin)
		[ -x "$B" ] && say "using the existing xray: $("$B" version 2>/dev/null | head -n1)" \
			|| say "WARNING: xray_storage is system but $B does not exist (install xray-core or choose ram/flash)"
	else
		B=$(ucode /usr/lib/xguard/gen.uc xraybin)
		A=$(xguardctl arch)
		LX="$HERE/xray-$A.gz"
		if [ -n "$HERE" ] && [ -n "$A" ] && [ -s "$LX" ] && [ -s "$LX.sha256" ]; then
			say "installing xray-$A.gz from this directory into $S"
			W=$(cut -d' ' -f1 "$LX.sha256")
			if [ "$(ucode /usr/lib/xguard/gen.uc get enabled 0)" = 1 ]; then
				xguardctl push-xray "$W" < "$LX" || say "WARNING: could not install $LX"
			else
				mkdir -p "$(dirname "$B")"
				rm -f "$B" "$B.new"
				if gunzip -c "$LX" > "$B.new" && [ "$(sha256sum "$B.new" | cut -d' ' -f1)" = "$W" ] && chmod 755 "$B.new" && "$B.new" version >/dev/null 2>&1; then
					mv "$B.new" "$B"
					say "xray installed: $("$B" version 2>/dev/null | head -n1)"
				else
					rm -f "$B.new"
					say "WARNING: $LX could not be installed (space, checksum or wrong CPU); trying the download sources"
					xguardctl fetch-xray || true
				fi
			fi
		elif [ -x "$B" ] && "$B" version >/dev/null 2>&1; then
			say "xray already present in $S: $("$B" version 2>/dev/null | head -n1)  (xguardctl update-xray replaces it)"
		else
			say "downloading xray-core for $(xguardctl arch) into $S (about 10-15 MB)"
			xguardctl fetch-xray || say "WARNING: xray could not be downloaded now; xguard retries when you enable it (Settings -> xray sources)"
		fi
	fi
fi

# the router's LAN address: network.lan if there is one, else the first private address not on a WAN interface
IP=$(uci -q get network.lan.ipaddr | cut -d/ -f1)
if [ -z "$IP" ]; then
	W=" $(xguardctl wan 2>/dev/null | tr '\n' ' ') "
	IP=$(ip -4 -o addr show 2>/dev/null | awk '{ split($4, a, "/"); print $2, a[1] }' | while read -r d a; do
		case "$W" in *" $d "*) continue;; esac
		case "$a" in 192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) echo "$a"; break;; esac
	done)
fi
say "done: $(cat /etc/xguard.version 2>/dev/null)"
say "open http://${IP:-<router>}/xguard/ (log in with the root password), add a node, choose what goes through the VPN, switch it on."
