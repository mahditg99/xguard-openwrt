#!/bin/sh
# Generator checks for the 2.0 features: per-user blacklists, xray storage, CPU architecture, WAN detection,
# memory sizing. Runs the REAL core.uc / gen.uc in a sandbox under /tmp/xgfeat; touches nothing else.
#
#   tar cf - -C files/usr/lib/xguard . | ssh root@router 'rm -rf /tmp/xgfeat && mkdir -p /tmp/xgfeat/lib && tar xf - -C /tmp/xgfeat/lib'
#   ssh root@router 'sh -s' < tests/test-features.sh
#
# Needs ucode (+ ucode-mod-fs, ucode-mod-uci). Works on OpenWrt 22.03 and newer.

SIM=/tmp/xgfeat
pass=0; fail=0
ok()  { echo "PASS  $*"; pass=$((pass+1)); }
bad() { echo "FAIL  $*"; fail=$((fail+1)); }
eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$2', got '$3')"; fi; }
has() { if echo "$3" | grep -q -- "$2"; then ok "$1"; else bad "$1 (no '$2')"; fi; }
hasnt() { if echo "$3" | grep -q -- "$2"; then bad "$1 (unexpected '$2')"; else ok "$1"; fi; }

rm -rf $SIM/conf $SIM/run $SIM/etc
mkdir -p $SIM/conf $SIM/run $SIM/etc
export XGUARD_CONFDIR=$SIM/conf XGUARD_RUN=$SIM/run XGUARD_ETC=$SIM/etc XGUARD_LEASES=$SIM/leases
G="ucode $SIM/lib/gen.uc"
echo "1700000000 aa:bb:cc:dd:ee:01 192.168.5.77 phone *" > $SIM/leases

cat > $SIM/conf/xguard <<'EOF'
config main 'main'
	option enabled '1'
	option node 'n1'
	list source 'github'
	list source 'https://mirror.example/x/xray-{arch}.gz'

config node 'n1'
	option type 'link'
	option link 'vless://11111111-2222-3333-4444-555555555555@203.0.113.7:443?type=tcp&security=reality&sni=www.microsoft.com&pbk=AAAA&sid=ab12#b'

config bypass
	list cidr 'example.ir'
	list cidr 'shared.com'

config block
	list target 'globalbad.com'

config ublock
	option name 'kid'
	option ip '192.168.5.60'
	list target 'instagram.com'
	list target 'shared.com'
	list target 'keyword:game'
	list target '203.0.113.0/24'
	list target 'globalbad.com'

config ublock
	option name 'phone'
	option mac 'AA:BB:CC:DD:EE:01'
	list target 'instagram.com'

config ublock
	option name 'off'
	option ip '192.168.5.61'
	option enabled '0'
	list target 'netflix.com'

config ublock
	option name 'broken'
	option ip 'not-an-ip'
	list target 'x.com'
EOF

echo "== per-user blacklist: nftables"
NFT=$($G nft)
has   "IP target -> static set for user 1"            'set ub1_ip' "$NFT"
has   "user 1 drops its CIDR, matched by source IP"    'ip saddr 192.168.5.60 ip daddr @ub1_ip counter drop' "$NFT"
has   "user 1 drops resolved domain addresses"         'ip saddr 192.168.5.60 ip daddr @ub1_dyn counter drop' "$NFT"
has   "MAC user matched by ether address"              'ether saddr aa:bb:cc:dd:ee:01 ip daddr @ub2_dyn counter drop' "$NFT"
hasnt "MAC user without IP targets has no static set"  'set ub2_ip' "$NFT"
hasnt "disabled user generates nothing"                '192.168.5.61' "$NFT"
hasnt "user with an invalid address is skipped"        'ub3_' "$NFT"
eq    "per-user drops sit in prerouting before the redirect" "block_pre" "$(echo "$NFT" | awk '/chain /{c=$2} /@ub1_dyn counter drop/{print c; exit}')"

echo "== per-user blacklist: seeds survive a reload"
SEED=$(ucode -e "import { load_config, gen_nft } from '$SIM/lib/core.uc'; print(gen_nft(load_config(), { users: {}, clients: {}, dyn: [], ub: { ub1_dyn: [ '1.2.3.4', 'junk' ] } }));")
has   "carried addresses are loaded into ub1_dyn"      'elements = { 1.2.3.4 }' "$SEED"

echo "== per-user blacklist: xray"
X=$($G xray n1)
has   "source+domain rule refuses user 1 in the tunnel" '"source": \[ "192.168.5.60" \]' "$(echo "$X" | tr -d '\n' | sed 's/  */ /g')"
has   "MAC user resolved to its lease IP for xray"     '192.168.5.77' "$X"
has   "keyword entries go to xray"                     'keyword:game' "$X"
has   "sniffing is on"                                 '"routeOnly": true' "$X"
eq    "global blacklist rule comes first, then the users, then exemptions" "block block block direct" \
      "$(echo "$X" | tr -d '\n ' | grep -o '"outboundTag":"[a-z-]*"' | sed 's/"outboundTag":"//; s/"//' | grep -v 'dns-out' | head -4 | tr '\n' ' ' | sed 's/ $//')"

echo "== per-user blacklist: dnsmasq nftset groups"
NS=$($G nftsets)
has   "a domain needed by several sets is ONE group"   '^G bypass_dyn,ub1_dyn shared.com$' "$NS"
has   "two users blocking the same domain share a line" '^G ub1_dyn,ub2_dyn instagram.com$' "$NS"
has   "exempted-only domain"                           '^G bypass_dyn example.ir$' "$NS"
hasnt "globally blocked domains never get an nftset"   'globalbad' "$NS"
hasnt "keyword entries cannot be dnsmasq rules"        'game' "$NS"
has   "signature per set"                              '^S ub1_dyn instagram.com shared.com$' "$NS"

echo "== xray storage"
eq "default storage is ram"                "ram" "$($G storage)"
eq "ram binary lives in the run dir"       "$SIM/run/xray" "$($G xraybin)"
eq "flash binary path"                     "/usr/share/xguard/xray" "$($G xraybin flash)"
uci -c $SIM/conf set xguard.main.xray_storage=system; uci -c $SIM/conf commit xguard
eq "system storage default path"           "/usr/bin/xray" "$($G xraybin)"
uci -c $SIM/conf set xguard.main.xray_path=/opt/xray; uci -c $SIM/conf commit xguard
eq "system storage custom path"            "/opt/xray" "$($G xraybin)"
uci -c $SIM/conf set xguard.main.xray_storage=bogus; uci -c $SIM/conf commit xguard
eq "unknown storage falls back to ram"     "ram" "$($G storage)"

echo "== CPU architecture -> Xray-core build"
for pair in aarch64_cortex-a53:arm64-v8a mipsel_24kc:mips32le mips_24kc:mips32 arm_cortex-a7_neon-vfpv4:arm32-v7a \
            arm_cortex-a9_vfpv3-d16:arm32-v7a arm_arm1176jzf-s_vfp:arm32-v6 arm_arm926ej-s:arm32-v5 x86_64:64 i386_pentium4:32 \
            mips64_octeonplus:mips64 riscv64_riscv64:riscv64 aarch64_generic:arm64-v8a; do
	a=${pair%%:*}; want=${pair#*:}
	echo "DISTRIB_ARCH='$a'" > $SIM/release
	eq "arch $a" "$want" "$(XGUARD_RELEASE=$SIM/release $G arch)"
done
echo "DISTRIB_ARCH='aarch64_cortex-a53'" > $SIM/release
has "{arch} in sources is replaced"        'https://mirror.example/x/xray-arm64-v8a.gz' "$(XGUARD_RELEASE=$SIM/release $G sources)"

echo "== WAN detection"
cat > $SIM/conf/firewall <<'EOF'
config zone
	option name 'lan'
	list network 'lan'
config zone
	option name 'wan'
	list network 'wan'
	list network 'wwan'
	list network 'vpn0'
	option masq '1'
EOF
cat > $SIM/conf/network <<'EOF'
config interface 'lan'
	option device 'br-lan'
	option proto 'static'
config interface 'wan'
	option device 'eth1'
	option proto 'pppoe'
config interface 'wwan'
	option proto 'dhcp'
config interface 'vpn0'
	option proto 'wireguard'
EOF
cat > $SIM/conf/wireless <<'EOF'
config wifi-iface 'sta'
	option mode 'sta'
	option network 'wwan'
	option ifname 'phy0-sta0'
EOF
W=$($G wanifs | tr '\n' ' ')
eq "masq zone networks: pppoe device, its port, Wi-Fi client, wireguard" "pppoe-wan eth1 vpn0 phy0-sta0 " "$W"
hasnt "the LAN bridge is never a WAN"      'br-lan' "$W"
uci -c $SIM/conf add_list xguard.main.wan_if=eth9; uci -c $SIM/conf commit xguard
eq "configured wan_if wins"                "eth9" "$($G wanifs)"
has "kill-switch uses it"                  'elements = { "eth9" }' "$($G nft | grep -A3 'set wan_ifs')"

echo "== router_mode vpn: the direct DNS of the exempted domains is not tunnelled"
hasnt "no router chains by default"        'chain router_tcp' "$($G nft)"
uci -c $SIM/conf set xguard.main.router_mode=vpn; uci -c $SIM/conf set xguard.main.dns_bypass=9.9.9.9; uci -c $SIM/conf commit xguard
RN=$($G nft)
has   "router TCP skips the bypass DNS server"   'ip daddr 9.9.9.9 tcp dport 53 return' "$RN"
has   "router UDP skips the bypass DNS server"   'ip daddr 9.9.9.9 udp dport 53 return' "$RN"
eq    "both router chains carry the rule" "2" "$(echo "$RN" | grep -c 'ip daddr 9.9.9.9 udp dport 53 return')"
uci -c $SIM/conf delete xguard.main.dns_bypass; uci -c $SIM/conf set xguard.main.router_mode=direct; uci -c $SIM/conf commit xguard

echo "== GitHub release helpers (ghlib.sh): asset address from the release JSON"
cat > $SIM/rel.json <<'EOF'
{
  "url": "https://api.github.com/repos/o/r/releases/111",
  "assets_url": "https://api.github.com/repos/o/r/releases/111/assets",
  "tag_name": "v9.9.9",
  "name": "xguard v9.9.9",
  "author": { "login": "x", "url": "https://api.github.com/users/x" },
  "assets": [
    {
      "url": "https://api.github.com/repos/o/r/releases/assets/501",
      "id": 501,
      "name": "SHA256SUMS",
      "uploader": { "login": "bot", "url": "https://api.github.com/users/bot" },
      "browser_download_url": "https://github.com/o/r/releases/download/v9.9.9/SHA256SUMS"
    },
    {
      "url": "https://api.github.com/repos/o/r/releases/assets/502",
      "id": 502,
      "name": "xguard_9.9.9-1_all.ipk",
      "browser_download_url": "https://github.com/o/r/releases/download/v9.9.9/xguard_9.9.9-1_all.ipk"
    },
    {
      "url": "https://api.github.com/repos/o/r/releases/assets/503",
      "id": 503,
      "name": "Xray-linux-arm64-v8a.zip.dgst"
    }
  ]
}
EOF
. $SIM/lib/ghlib.sh
eq "ipk asset"                "https://api.github.com/repos/o/r/releases/assets/502" "$(gh_asset_url $SIM/rel.json xguard_9.9.9-1_all.ipk)"
eq "first asset (not the release url)" "https://api.github.com/repos/o/r/releases/assets/501" "$(gh_asset_url $SIM/rel.json SHA256SUMS)"
eq "dgst asset"               "https://api.github.com/repos/o/r/releases/assets/503" "$(gh_asset_url $SIM/rel.json Xray-linux-arm64-v8a.zip.dgst)"
eq "a name that is not there" "" "$(gh_asset_url $SIM/rel.json nothing.ipk)"
eq "a prefix of a name is not a match" "" "$(gh_asset_url $SIM/rel.json xguard_9.9.9-1_all)"
tr -d '\n' < $SIM/rel.json | sed 's/  */ /g' > $SIM/rel1.json
eq "the API sends one line: ipk asset" "https://api.github.com/repos/o/r/releases/assets/502" "$(gh_asset_url $SIM/rel1.json xguard_9.9.9-1_all.ipk)"
eq "the API sends one line: first asset" "https://api.github.com/repos/o/r/releases/assets/501" "$(gh_asset_url $SIM/rel1.json SHA256SUMS)"

echo "== memory sizing"
mi() { echo "MemTotal: $1 kB" > $SIM/meminfo; XGUARD_MEMINFO=$SIM/meminfo $G memlimits; }
eq "128 MB router"   "28 46"   "$(mi 124000)"
eq "256 MB router"   "64 110"  "$(mi 239788)"
eq "512 MB router"   "128 200" "$(mi 500000)"
uci -c $SIM/conf set xguard.main.mem_limit=40; uci -c $SIM/conf commit xguard
eq "explicit mem_limit wins" "40 110" "$(mi 239788)"

echo
echo "passed=$pass failed=$fail"
[ $fail = 0 ]
