#!/bin/sh
# DNS-rebinding exemption of the exempted domains: runs the REAL xguardd (guard / unguard) with the REAL uci and ucode
# generators against a scratch copy of the config under /tmp/xgrebind; nft, ip and logger are stubs.
# Expects /tmp/xgrebind/lib/ to hold the contents of files/usr/lib/xguard and files/usr/sbin/xguardd.

SIM=/tmp/xgrebind
RUN=$SIM/run
pass=0; fail=0
check() { # check "desc" expected actual
	if [ "$2" = "$3" ]; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (expected '$2', got '$3')"; fail=$((fail+1)); fi
}

rm -rf $SIM/run $SIM/bin $SIM/etc $SIM/conf $SIM/save
mkdir -p $SIM/bin $SIM/etc $SIM/conf $SIM/save $RUN
for c in nft ip logger; do printf '#!/bin/sh\nexit 0\n' > $SIM/bin/$c; done
UCI=$(command -v uci)
printf '#!/bin/sh\nexec %s -c %s/conf -P %s/save "$@"\n' "$UCI" $SIM $SIM > $SIM/bin/uci
printf '#!/bin/sh\nexit 0\n' > $SIM/bin/dnsmasq-init
chmod +x $SIM/bin/*

export PATH=$SIM/bin:$PATH
export XGUARD_RUN=$RUN XGUARD_LIB=$SIM/lib XGUARD_CONF=$SIM/conf/xguard XGUARD_CONFDIR=$SIM/conf
export XGUARD_ETC=$SIM/etc XGUARD_DNSMASQ_INIT=$SIM/bin/dnsmasq-init

printf "config dnsmasq\n\toption rebind_protection '1'\n\tlist rebind_domain 'mine.example'\n" > $SIM/conf/dhcp

conf() { # conf <enabled> <dns_bypass> <entry>...
	local en=$1 dns=$2 e; shift 2
	{
		printf "config main 'main'\n\toption enabled '%s'\n\toption dns_bypass '%s'\n\tlist wan_if 'wan'\n\n" "$en" "$dns"
		printf "config bypass\n"
		for e in "$@"; do printf "\tlist cidr '%s'\n" "$e"; done
		printf "\nconfig block\n\tlist target 'blocked.internal'\n"
	} > $SIM/conf/xguard
}
apply() { sh $SIM/lib/xguardd guard >/dev/null 2>&1; }
srv() { echo $(uci -q get dhcp.@dnsmasq[0].server); }
order() { uci -q get dhcp.@dnsmasq[0].strictorder || echo unset; }
list() { echo $(uci -q get dhcp.@dnsmasq[0].rebind_domain | tr ' ' '\n' | sort); }

conf 1 192.168.2.97 '*.corp.internal' 'full:one.host.internal' 'mine.example' 'blocked.internal' '10.0.0.0/8'
apply
check "private dns_bypass: exempted domains are added" "corp.internal mine.example one.host.internal" "$(list)"
apply
check "second run changes nothing" "corp.internal mine.example one.host.internal" "$(list)"

conf 1 192.168.2.97 'corp.internal'
apply
check "removed domain is dropped, the user's own entry stays" "corp.internal mine.example" "$(list)"

conf 1 178.22.122.100 'corp.internal'
apply
check "public dns_bypass: protection stays on" "mine.example" "$(list)"

conf 1 '' 'corp.internal'
apply
check "automatic resolver: protection stays on" "mine.example" "$(list)"

for ip in 10.1.2.3 172.16.0.1 172.31.255.1 100.64.0.1; do
	conf 1 $ip 'corp.internal'; apply
	check "$ip counts as private" "corp.internal mine.example" "$(list)"
done
for ip in 172.32.0.1 100.128.0.1 11.0.0.1; do
	conf 1 $ip 'corp.internal'; apply
	check "$ip counts as public" "mine.example" "$(list)"
done

conf 1 '178.22.122.100 192.168.2.97:5353' 'corp.internal'; apply
check "two plain servers: dnsmasq asks both" "127.0.0.1#15353 /corp.internal/178.22.122.100 /corp.internal/192.168.2.97#5353 /blocked.internal/" "$(srv)"
check "one of them is private: private answers are accepted" "corp.internal mine.example" "$(list)"
check "two plain servers: asked in order" "1" "$(order)"
conf 1 '178.22.122.100' 'corp.internal'; apply
check "one server: strictorder is put back (was not set)" "unset" "$(order)"
uci set dhcp.@dnsmasq[0].strictorder=0; uci commit dhcp
conf 1 '178.22.122.100 8.8.8.8' 'corp.internal'; apply; apply
check "strictorder replaces the user's value" "1" "$(order)"
sh $SIM/lib/xguardd unguard >/dev/null 2>&1
check "unguard restores the user's value" "0" "$(order)"
uci set dhcp.@dnsmasq[0].strictorder=1; uci commit dhcp; apply
sh $SIM/lib/xguardd unguard >/dev/null 2>&1
check "a strictorder of the user is left alone" "1" "$(order)"
uci -q delete dhcp.@dnsmasq[0].strictorder; uci commit dhcp
conf 1 'https://192.168.2.97/dns-query 178.22.122.100' 'corp.internal'; apply
check "a DoH server is never handed to dnsmasq" "127.0.0.1#15353 /blocked.internal/" "$(srv)"
check "private DoH server: private answers are accepted" "corp.internal mine.example" "$(list)"

conf 1 192.168.2.97 'corp.internal'; apply
conf 0 192.168.2.97 'corp.internal'; apply
check "guard with xguard disabled leaves the entries to unguard" "corp.internal mine.example" "$(list)"
sh $SIM/lib/xguardd unguard >/dev/null 2>&1
check "unguard (stop / removal) removes ours only" "mine.example" "$(list)"
check "no state file left" "no" "$([ -e $SIM/etc/rebind.added ] && echo yes || echo no)"

echo
echo "RESULT: $pass passed, $fail failed"
[ $fail = 0 ]
