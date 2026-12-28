#!/bin/sh
# What the web UI saves really reaches /etc/config: runs the REAL rpcd plugin (save_config / get_config) on a scratch
# config under /tmp/xgsave. Expects /tmp/xgsave/lib to hold files/usr/lib/xguard and files/usr/share/rpcd/ucode/xguard.uc.

SIM=/tmp/xgsave
pass=0; fail=0
eq() { if [ "$2" = "$3" ]; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (expected '$2', got '$3')"; fail=$((fail+1)); fi; }

rm -rf $SIM/conf; mkdir -p $SIM/conf /var/lock
export XGUARD_CONFDIR=$SIM/conf
sed "s#'/usr/lib/xguard/#'$SIM/lib/#" $SIM/lib/xguard.uc > $SIM/lib/plugin.uc
printf "config main 'main'\n\toption dns_remote 'tcp://1.1.1.1'\n\toption dns_bypass '9.9.9.9'\n" > $SIM/conf/xguard
cat > $SIM/save.uc <<'EOF'
let p = loadfile(getenv('PLUGIN'), { raw_mode: true })();
let r = p.xguard.save_config.call({ args: { config: json(ARGV[0]) } });
print(r.error ? 'error' : 'ok', '\n');
EOF
save() { PLUGIN=$SIM/lib/plugin.uc ucode -R $SIM/save.uc "$1"; }
get() { uci -c $SIM/conf -q get xguard.main.$1; }

eq "save answers ok"                         "ok" "$(save '{"main":{"probe_interval":"15","dns_remote":["https://1.1.1.1/dns-query","8.8.8.8"]}}')"
eq "a plain option is written"               "15" "$(get probe_interval)"
eq "a list replaces the old single option"   "https://1.1.1.1/dns-query 8.8.8.8" "$(get dns_remote)"
eq "what was not sent stays"                 "9.9.9.9" "$(get dns_bypass)"
for bad in tls://1.1.1.1 https+local://1.1.1.1/dns-query 1.1.1.999 dns.google; do
	eq "$bad is refused"                     "error" "$(save "{\"main\":{\"dns_bypass\":[\"$bad\"]}}")"
done
eq "a refused save changes nothing"          "9.9.9.9" "$(get dns_bypass)"
eq "one string (page of an older version)"   "ok 4.4.4.4" "$(save '{"main":{"dns_bypass":"4.4.4.4"}}') $(get dns_bypass)"
eq "an empty list removes the option"        "ok " "$(save '{"main":{"dns_bypass":[]}}') $(get dns_bypass)"

echo
echo "RESULT: $pass passed, $fail failed"
[ $fail = 0 ]
