'use strict';

// CLI used by xguardd and the init script.
//   gen.uc xray <node-id>     print xray config for that node
//   gen.uc nft [seed]         print nftables ruleset (nothing if disabled); "seed" restores today's quota usage
//   gen.uc order              print enabled node ids, preferred first
//   gen.uc nodeinfo <node-id> print: type|name|host|port|user|password|keyfile (for ssh nodes)
//   gen.uc vars               read /debug/vars json on stdin, print: known alive delay up down
//   gen.uc get <key> [def]    print a main option
//   gen.uc ifaces             print vpn interface names (for sysctl/ipv6 handling)
//   gen.uc sources            print xray download sources, one per line
//   gen.uc bypassdns          the exempted domains' direct DNS for dnsmasq, see below
//   gen.uc blockdns           print the blacklisted domains dnsmasq must refuse
//   gen.uc nftsets            dnsmasq nftset groups: "G <set,set..> <domain> <domain>.." lines, then "S <set> <signature>"
//   gen.uc wanifs             print the interfaces facing the internet (configured or detected), one per line
//   gen.uc memlimits          print: <GOMEMLIMIT MiB> <RSS restart MiB>
//   gen.uc arch               print the Xray-core build name for this CPU (arm64-v8a, mips32le, ...)
//   gen.uc xraybin [storage]  print where the xray binary lives (storage: ram|flash|system, default: configured)
//   gen.uc storage            print the configured xray storage

import { load_config, ordered_nodes, node_by_id, gen_xray, gen_nft, gen_lockdown, parse_vars, bypass_split, bypass_dns, quota_targets,
	nftset_groups, wan_ifaces, mem_limits, xray_arch, xray_bin, xray_storage } from './core.uc';
import { seeds, write_map } from './acctlib.uc';
import { stdin } from 'fs';

function out(s) {
	print(s);
}

let cmd = ARGV[0];
let cfg = load_config();

switch (cmd) {
case 'xray': {
	let n = node_by_id(cfg, ARGV[1]);
	if (!n)
		die('unknown or disabled node: ' + ARGV[1]);
	out(gen_xray(cfg, n) + '\n');
	break;
}
case 'nft': {
	// "nft"      = the ruleset as the configuration alone defines it (used to detect changes)
	// "nft seed" = the same, with today's usage of the quota users seeded into the counters/quotas (what gets loaded)
	let seed = (ARGV[1] == 'seed');
	let t = gen_nft(cfg, seed ? seeds() : null);
	if (t) {
		out(t);
		if (seed)
			write_map(quota_targets(cfg));
	}
	break;
}
case 'lockdown': {
	let t = gen_lockdown(cfg);
	if (t)
		out(t);
	break;
}
case 'order':
	for (let n in ordered_nodes(cfg))
		out(n['.name'] + '\n');
	break;
case 'nodeinfo': {
	let n = node_by_id(cfg, ARGV[1]);
	if (!n)
		die('unknown node');
	out(join('|', [ n.type || 'link', n.name || n['.name'], n.host || '', n.port || '22', n.user || 'root', n.password || '', n.keyfile || '' ]) + '\n');
	break;
}
case 'vars': {
	let r = parse_vars(stdin.read('all'));
	out(sprintf('%d %d %d %d %d\n', r.known ? 1 : 0, r.alive ? 1 : 0, r.delay, r.up, r.down));
	break;
}
case 'get': {
	let v = cfg.main[ARGV[1]];
	if (type(v) == 'bool')
		v = v ? '1' : '0';
	if (type(v) == 'array')
		v = join(' ', v);
	out((v == null || v === '' ? (ARGV[2] || '') : v) + '\n');
	break;
}
case 'ifaces':
	for (let i in cfg.ifaces)
		if (i.mode == 'vpn' || i.mode == 'block')
			out(i.name + '\n');
	break;
case 'bypassdns': {
	// line 1: plain resolvers dnsmasq asks directly (ip or ip#port, space separated; empty = xray asks, see bypass_dns)
	// line 2: 1 = one of the user's own servers has a private address (its answers may be private too), else 0
	// then one domain per line (domain:/full: entries; keyword: cannot be a dnsmasq rule)
	let bp = bypass_split(cfg.bypass);
	let b = bypass_dns(cfg.main);
	out(join(' ', map(b.plain ? b.list : [], (d) => d.host + (d.port != 53 ? '#' + d.port : ''))) + '\n');
	out((b.internal ? 1 : 0) + '\n');
	for (let d in bp.domains) {
		let m = match(d, /^(domain|full):(.+)$/);
		if (m)
			out(m[2] + '\n');
	}
	break;
}
case 'blockdns': {
	// blacklisted domains, one per line (domain:/full: entries; keyword: only works inside xray)
	for (let d in bypass_split(cfg.block).domains) {
		let m = match(d, /^(domain|full):(.+)$/);
		if (m)
			out(m[2] + '\n');
	}
	break;
}
case 'sources': {
	// "{arch}" in a source is replaced by this router's Xray-core build name (one mirror for all router models)
	let a = xray_arch();
	for (let s in (type(cfg.main.source) == 'array' ? cfg.main.source : (cfg.main.source ? [ cfg.main.source ] : [])))
		out(replace(s, '{arch}', a) + '\n');
	break;
}
case 'nftsets': {
	let g = nftset_groups(cfg);
	for (let x in g.groups)
		out('G ' + join(',', x.sets) + ' ' + join(' ', x.doms) + '\n');
	for (let k in sort(keys(g.sig)))
		out('S ' + k + ' ' + g.sig[k] + '\n');
	break;
}
case 'wanifs':
	for (let w in wan_ifaces(cfg.main))
		out(w + '\n');
	break;
case 'memlimits': {
	let l = mem_limits(cfg.main);
	out(sprintf('%d %d\n', l.limit, l.kill));
	break;
}
case 'arch':
	out(xray_arch() + '\n');
	break;
case 'xraybin':
	out(xray_bin(cfg.main, ARGV[1]) + '\n');
	break;
case 'storage':
	out(xray_storage(cfg.main) + '\n');
	break;
default:
	die('usage: gen.uc xray|nft|lockdown|order|nodeinfo|vars|get|ifaces|sources|bypassdns|blockdns|nftsets|wanifs|memlimits|arch|xraybin|storage');
}
