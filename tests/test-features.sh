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

echo "== several DNS servers and DNS types (dns_remote, dns_bypass)"
U="uci -c $SIM/conf"
flat() { $G xray ${1:-n1} 2>$SIM/warn | tr -d '\n\t ' ; }
setl() { # setl <key> <entry>...   (a uci list)
	local k=$1 e; shift
	$U -q delete xguard.main.$k
	for e in "$@"; do $U add_list xguard.main.$k="$e"; done
	$U commit xguard
}
has   "nothing configured: the default, through the tunnel" '{"address":"tcp://1.1.1.1"}\]' "$(flat)"
$U set xguard.main.dns_remote='tcp://9.9.9.9'; $U commit xguard
has   "one option (configs before 3.1) still works"     '{"address":"tcp://9.9.9.9"}\]' "$(flat)"
$U set xguard.main.dns_remote='tcp://9.9.9.9, 8.8.4.4'; $U commit xguard
has   "one option with two entries"                     '{"address":"tcp://9.9.9.9","timeoutMs":2000},{"address":"8.8.4.4"}\]' "$(flat)"
setl dns_remote https://1.1.1.1/dns-query https://dns.google 8.8.8.8:5353 tcp://9.9.9.9:54
has   "a list keeps its order; types, ports, default DoH path" \
      '{"address":"https://1.1.1.1/dns-query","timeoutMs":2000},{"address":"https://dns.google/dns-query","timeoutMs":2000},{"address":"8.8.8.8","port":5353,"timeoutMs":2000},{"address":"tcp://9.9.9.9:54"}\]' "$(flat)"
setl dns_remote https+local://1.1.1.1/dns-query localhost tls://1.1.1.1 1.1.1.999 1.1.1.1:99999 dns.google
has   "invalid entries never replace the tunnel's DNS by a local one" '{"address":"tcp://1.1.1.1"}\]' "$(flat)"
eq    "each invalid entry is reported"                  "6" "$(grep -c 'invalid dns_remote' $SIM/warn)"
$U set xguard.s1=node; $U set xguard.s1.type=ssh; $U set xguard.s1.host=203.0.113.20; $U set xguard.s1.user=root
setl dns_remote 8.8.8.8 https://1.1.1.1/dns-query
has   "SSH node (no UDP): plain DNS is asked over TCP"  '{"address":"tcp://8.8.8.8","timeoutMs":2000},{"address":"https://1.1.1.1/dns-query"}\]' "$(flat s1)"
$U delete xguard.s1; $U delete xguard.main.dns_remote; $U commit xguard

setl dns_bypass 178.22.122.100 192.168.2.97:5353
eq    "plain servers go to dnsmasq"                     "178.22.122.100 192.168.2.97#5353" "$($G bypassdns | sed -n 1p)"
eq    "one private server is enough for private answers" "1" "$($G bypassdns | sed -n 2p)"
eq    "then the domains"                                "example.ir shared.com" "$(echo $($G bypassdns | sed 1,2d))"
X=$(flat)
has   "xray knows both, for the exempted domains only"  '"tag":"dns-bypass1","domains":\["domain:example.ir","domain:shared.com"\],"skipFallback":true' "$X"
has   "both are asked directly"                         '"inboundTag":\["dns-bypass","dns-bypass1"\],"outboundTag":"direct"' "$X"
$U set xguard.main.router_mode=vpn; $U commit xguard
RN=$($G nft)
has   "router rules skip the first server"              'ip daddr 178.22.122.100 udp dport 53 return' "$RN"
has   "router rules skip the second one, on its port"   'ip daddr 192.168.2.97 tcp dport 5353 return' "$RN"
setl dns_bypass https://doh.example.ir/dns-query 178.22.122.100
eq    "an encrypted entry: dnsmasq leaves the list to xray" "" "$($G bypassdns | sed -n 1p)"
hasnt "and the router rules need no exception"          'ip daddr 178.22.122.100 udp' "$($G nft)"
$U set xguard.main.router_mode=direct; $U commit xguard
X=$(flat)
has   "the DoH server's own name uses the bootstrap DNS" '"tag":"dns-boot0","address":"1.1.1.1","domains":\["full:doh.example.ir"\]' "$X"
has   "and goes out directly, resolved by xray itself"  '"inboundTag":\["dns-bypass","dns-bypass1"\],"outboundTag":"direct-dns"' "$X"
has   "that outbound exists"                            '"tag":"direct-dns","protocol":"freedom"' "$X"
$U delete xguard.main.dns_bypass; $U commit xguard
hasnt "no extra outbound without a named server"        'direct-dns' "$(flat)"

echo "== outbound form by xray version (26.12.22 dropped vnext/servers, before 25.10 there is nothing else)"
ver() { echo "Xray $1 (Xray, Penetrates Everything.) abc (go1.27 linux/arm64)" > $SIM/run/xray.version; }
JV='{"protocol":"vless","settings":{"vnext":[{"address":"203.0.113.9","port":443,"users":[{"id":"u-1","encryption":"none"}]}]}}'
JS='{"protocol":"socks","settings":{"servers":[{"address":"203.0.113.9","port":1080,"users":[{"user":"a","pass":"b"}]}]}}'
J2='{"protocol":"socks","settings":{"servers":[{"address":"203.0.113.9","port":1},{"address":"203.0.113.10","port":2}]}}'
$U set xguard.jv=node; $U set xguard.jv.type=json; $U set xguard.jv.json="$JV"
$U set xguard.js=node; $U set xguard.js.type=json; $U set xguard.js.json="$JS"
$U set xguard.j2=node; $U set xguard.j2.type=json; $U set xguard.j2.json="$J2"
$U set xguard.s1=node; $U set xguard.s1.type=ssh; $U set xguard.s1.host=203.0.113.20; $U commit xguard
for v in 1.8.24 25.1.30 25.9.11 26.11.9; do
	ver $v
	has "$v: link node, classic form"              '"vnext":\[{"address":"203.0.113.7","port":443,"users":' "$(flat)"
	has "$v: SSH node, classic form"               '"servers":\[{"address":"127.0.0.1","port":10809}\]' "$(flat s1)"
done
for v in 26.12.22 27.1.1; do
	ver $v
	hasnt "$v: no vnext anywhere"                  'vnext' "$(flat)$(flat jv)"
	has "$v: link node, flat form"                 '"settings":{"address":"203.0.113.7","port":443,' "$(flat)"
	has "$v: SSH node, flat form"                  '"settings":{"address":"127.0.0.1","port":10809}' "$(flat s1)"
	has "$v: a JSON node with vnext is converted"  '"settings":{"address":"203.0.113.9","port":443,"id":"u-1","encryption":"none"}' "$(flat jv)"
	has "$v: a JSON node with servers and a user"  '"settings":{"address":"203.0.113.9","port":1080,"user":"a","pass":"b"}' "$(flat js)"
	has "$v: several servers cannot be converted"  '"servers":\[{"address":"203.0.113.9"' "$(flat j2)"
done
rm -f $SIM/run/xray.version
has   "unknown version: flat (the current xray)"      '"settings":{"address":"127.0.0.1","port":10809}' "$(flat s1)"
for n in jv js j2 s1; do $U delete xguard.$n; done; $U commit xguard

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
