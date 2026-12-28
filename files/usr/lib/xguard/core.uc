'use strict';

// xguard core: UCI loading, xray config generation, nftables ruleset generation.
// Pure-ish: only reads UCI, /tmp/dhcp.leases and /tmp/xguard/* and returns strings/objects.

import { cursor } from 'uci';
import { readfile, popen } from 'fs';
import { parse_link } from './links.uc';

const RUN = '/tmp/xguard';
const MARK = '0x58000000';

function isnan(x) {
	return type(x) == 'double' && x != x;
}

// slice() is not a builtin before ucode 2023 (OpenWrt 22.03): array slice with JS semantics (negative = from the end)
function aslice(a, start, end) {
	let n = length(a);
	start = (start == null) ? 0 : (start < 0 ? max(n + start, 0) : min(start, n));
	end = (end == null) ? n : (end < 0 ? max(n + end, 0) : min(end, n));
	let r = [];
	for (let i = start; i < end; i++)
		push(r, a[i]);
	return r;
}

function arr(v) {
	if (v == null || v === '')
		return [];
	return (type(v) == 'array') ? v : [ v ];
}

function mget(m, k, def) {
	let v = m[k];
	return (v == null || v === '') ? def : v;
}

function mint(m, k, def) {
	let n = int(mget(m, k, def));
	return isnan(n) ? def : n;
}

const RE_IFACE = /^[A-Za-z0-9_.@:+-]{1,15}$/;
const RE_IP = /^[0-9]{1,3}(\.[0-9]{1,3}){3}(\/[0-9]{1,2})?$/;
const RE_MAC = /^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$/;

function sid(s) {
	return s['.name'];
}

// bypass entries are either an IPv4/CIDR (handled by nftables, never reaches xray) or a domain
// (handled by an xray routing rule -> "direct"). geosite:/geoip: are refused: the .dat files are not shipped.
const RE_HOST = /^([A-Za-z0-9_-]+\.)*[A-Za-z0-9_-]+$/;

// -> { kind: 'ip'|'domain', value } or null when the entry is not valid
function classify_bypass(entry) {
	let e = trim('' + entry);
	if (match(e, RE_IP)) {
		let ok = true;
		for (let o in split(split(e, '/')[0], '.'))
			if (int(o) > 255)
				ok = false;
		let bits = split(e, '/')[1];
		if (bits != null && int(bits) > 32)
			ok = false;
		return ok ? { kind: 'ip', value: e } : null;
	}
	let pfx = 'domain';
	let wild = false;
	let m = match(e, /^(domain|full|keyword):(.+)$/);
	if (m) {
		pfx = m[1];
		e = m[2];
	}
	// "*.ir" / ".ir" / "*.example.ir" = that suffix and everything below it (xray: domain:ir)
	let w = (pfx == 'domain') ? match(e, /^\*?\.(.+)$/) : null;
	if (w) {
		wild = true;
		e = w[1];
	}
	e = lc(e);
	if (length(e) > 253 || !match(e, RE_HOST))
		return null;
	if (pfx != 'keyword') {
		if (wild && index(e, '.') < 0) {
			if (!match(e, /^[a-z][a-z0-9-]*$/))		// a bare top-level domain such as "ir"
				return null;
		} else if (index(e, '.') < 0 || match(e, /\.[0-9]+$/))
			return null;		// a bare word / "1.2.3" is almost always a typo; use keyword: on purpose
	}
	return { kind: 'domain', value: pfx + ':' + e };
}

function bypass_split(list) {
	let r = { ips: [], domains: [], bad: [] };
	for (let b in list) {
		let c = classify_bypass(b);
		if (!c)
			push(r.bad, b);
		else
			push(c.kind == 'ip' ? r.ips : r.domains, c.value);
	}
	return r;
}

// UCI cursor on xguard's config. The package is loaded explicitly: the uci module of OpenWrt 22.03 (ucode 2022)
// does not load it on foreach() and silently iterates over nothing.
function xg_cursor() {
	let dir = getenv('XGUARD_CONFDIR');	// test hook
	let c = dir ? cursor(dir, dir + '/.save') : cursor();
	c.load('xguard');
	return c;
}

function load_config() {
	let c = xg_cursor();
	let cfg = { main: {}, nodes: [], ifaces: [], devices: [], bypass: [], block: [], limits: [], quotas: [], ublocks: [] };

	c.foreach('xguard', 'main', (s) => { cfg.main = s; });
	c.foreach('xguard', 'node', (s) => { if (s.enabled != '0') push(cfg.nodes, s); });
	c.foreach('xguard', 'iface', (s) => { if (match(s.name || '', RE_IFACE)) push(cfg.ifaces, s); });
	c.foreach('xguard', 'device', (s) => { push(cfg.devices, s); });
	c.foreach('xguard', 'bypass', (s) => { for (let x in arr(s.cidr)) push(cfg.bypass, x); });
	c.foreach('xguard', 'limit', (s) => { push(cfg.limits, s); });
	c.foreach('xguard', 'quota', (s) => { push(cfg.quotas, s); });
	c.foreach('xguard', 'block', (s) => { for (let x in arr(s.target)) push(cfg.block, x); });
	c.foreach('xguard', 'ublock', (s) => { if (s.enabled != '0') push(cfg.ublocks, s); });

	cfg.main.enabled = (mget(cfg.main, 'enabled', '0') == '1');
	return cfg;
}

// ------------------------------------------------------------- device / platform

function readfile_env(env, path) {
	return readfile(getenv(env) || path) || '';
}

// MemTotal in kB (XGUARD_MEMINFO = test hook)
function mem_total_kb() {
	let m = match(readfile_env('XGUARD_MEMINFO', '/proc/meminfo'), /MemTotal:[ \t]+([0-9]+)/);
	return m ? int(m[1]) : 131072;
}

// Go soft memory limit / RSS restart threshold (MiB). Empty options = sized from the router's RAM:
// 128 MB boards (4A Gigabit) keep the tight values xguard was built with, bigger ones get room to breathe.
function mem_limits(m) {
	let tot = mem_total_kb();
	let auto = (tot <= 160000) ? [ 28, 46 ] : (tot <= 300000) ? [ 64, 110 ] : (tot <= 600000) ? [ 128, 200 ] : [ 256, 400 ];
	return { limit: mint(m, 'mem_limit', auto[0]), kill: mint(m, 'rss_kill', auto[1]) };
}

// Name of the official Xray-core build for this CPU (the suffix of Xray-linux-<arch>.zip; also what our xray-<arch>.gz
// release assets are called). Derived from DISTRIB_ARCH (package architecture), which also tells the ARM generation.
function xray_arch() {
	let a = match(readfile_env('XGUARD_RELEASE', '/etc/openwrt_release'), /DISTRIB_ARCH='?([A-Za-z0-9_.+-]+)/);
	a = a ? a[1] : '';
	let rules = [
		[ /^aarch64/, 'arm64-v8a' ],
		[ /^arm_(cortex-a|neoverse)/, 'arm32-v7a' ],
		[ /^arm_(arm1176|mpcore)/, 'arm32-v6' ],
		[ /^arm_/, 'arm32-v5' ],
		[ /^mips64el/, 'mips64le' ],
		[ /^mips64/, 'mips64' ],
		[ /^mipsel/, 'mips32le' ],
		[ /^mips/, 'mips32' ],
		[ /^x86_64/, '64' ],
		[ /^i[3-6]86/, '32' ],
		[ /^riscv64/, 'riscv64' ],
		[ /^loongarch64/, 'loong64' ]
	];
	for (let r in rules)
		if (match(a, r[0]))
			return r[1];
	return '';
}

// Where the xray binary lives:  ram    = tmpfs, re-fetched after every boot (default; nothing written to flash)
//                               flash  = on the router's own storage, survives reboots, frees ~30 MB of RAM
//                               system = an existing binary (e.g. the xray-core package), never replaced by xguard
const FLASH_XRAY = '/usr/share/xguard/xray';

function xray_storage(m) {
	let s = mget(m, 'xray_storage', 'ram');
	return (s in [ 'ram', 'flash', 'system' ]) ? s : 'ram';
}

function xray_bin(m, storage) {
	storage = storage || xray_storage(m);
	if (storage == 'flash')
		return getenv('XGUARD_FLASH_XRAY') || FLASH_XRAY;
	if (storage == 'system')
		return mget(m, 'xray_path', '/usr/bin/xray');
	return (getenv('XGUARD_RUN') || RUN) + '/xray';
}

// Interfaces that face the internet (the kill-switch drops VPN clients towards them). `list wan_if` wins; without
// it they are found from the firewall: the networks of every masquerading zone (that is what "wan" means in
// OpenWrt, whatever the uplink is: a wan port, PPPoE, a Wi-Fi client link, USB tethering ...), plus the device that
// carries the default route right now. Names that do not exist (yet) are harmless in an nft ifname set.
function wan_ifaces(m) {
	let fixed = filter(arr(m.wan_if), (x) => match(x, RE_IFACE));
	if (length(fixed))
		return fixed;
	let r = [];
	let add = (x) => { if (type(x) == 'string' && match(x, RE_IFACE) && !(x in r) && x != 'lo' && !match(x, /^br-lan/)) push(r, x); };
	let nets = [];
	let dir = getenv('XGUARD_CONFDIR');
	let c = dir ? cursor(dir, dir + '/.save') : cursor();
	c.load('firewall');
	c.load('network');
	c.load('wireless');
	c.foreach('firewall', 'zone', (z) => {
		if (z.masq == '1')
			for (let n in arr(z.network))
				for (let x in split(n, /[ \t]+/))
					if (x != '' && !(x in nets))
						push(nets, x);
	});
	for (let n in nets) {
		let s = c.get_all('network', n);
		if (!s)
			continue;
		let p = s.proto || '';
		if (p == 'pppoe' || p == 'pppoa' || p == 'pptp' || p == 'l2tp')
			add(p + '-' + n);
		else if (p == 'wireguard' || p == '3g' || p == 'qmi' || p == 'ncm')
			add(n);
		add(s.device);
		add(s.ifname);	// before 21.02
	}
	// Wi-Fi client uplinks: their device name is only known once they are up; this is the name OpenWrt gives them
	c.foreach('wireless', 'wifi-iface', (w) => {
		if (w.mode == 'sta' && w.network && length(filter(split('' + w.network, /[ \t]+/), (x) => x in nets)))
			add(w.ifname);
	});
	// live state: the real layer-3 devices of those networks and of the default route
	let st = readfile_env('XGUARD_WANSTATE', '');
	if (st == '' && !dir) {
		let p = popen('ubus -S call network.interface dump 2>/dev/null', 'r');
		if (p) {
			st = p.read('all') || '';
			p.close();
		}
	}
	let j = null;
	try { j = json(st); } catch (e) {}
	let ifs = (type(j) == 'object' && type(j.interface) == 'array') ? j.interface : [];
	for (let i in ifs)
		if (i.interface in nets) {
			add(i.l3_device);
			add(i.device);
		}
	// no masquerading zone at all (unusual firewall setup): fall back to whatever carries the default route.
	// Not combined with the zones: a LAN network with a static gateway also has a "default route".
	if (!length(r))
		for (let i in ifs)
			for (let rt in (type(i.route) == 'array' ? i.route : []))
				if (rt.target == '0.0.0.0' && rt.mask == 0 && i.interface != 'loopback')
					add(i.l3_device);
	if (!length(r))
		r = [ 'wan' ];
	return r;
}

// preferred node first, then the other enabled nodes in config order
function ordered_nodes(cfg) {
	let pref = mget(cfg.main, 'node', '');
	let first = [], rest = [];
	for (let n in cfg.nodes)
		push((sid(n) == pref) ? first : rest, n);
	return [ ...first, ...rest ];
}

function node_by_id(cfg, id) {
	for (let n in cfg.nodes)
		if (sid(n) == id)
			return n;
	return null;
}

// clients seen today, written by the accounting harvester (acctlib.uc): "ip dev mac" per line, "-" = unknown.
// Needed because dhcp.leases is empty after a reboot until every client renews, and static clients never appear there.
function known_clients() {
	let r = [];
	for (let line in split(readfile((getenv('XGUARD_RUN') || RUN) + '/acct/known') || '', '\n')) {
		let f = split(line, ' ');
		if (length(f) >= 3 && match(f[0], RE_IP))
			push(r, { ip: f[0], dev: f[1], mac: lc(f[2]) });
	}
	return r;
}

function lease_ips(mac) {
	let ips = [];
	let txt = readfile(getenv('XGUARD_LEASES') || '/tmp/dhcp.leases');
	mac = lc(mac);
	for (let line in split(txt || '', '\n')) {
		let f = split(line, ' ');
		if (length(f) >= 3 && lc(f[1]) == mac && match(f[2], RE_IP))
			push(ips, f[2]);
	}
	for (let c in known_clients())
		if (c.mac == mac && !(c.ip in ips))
			push(ips, c.ip);
	return ips;
}

// ------------------------------------------------------------- per-user blacklists
//
// `config ublock`: destinations one client (IP or MAC) may not reach; everybody else is unaffected.
//   IPv4/CIDR targets  -> nft set ub<N>_ip, dropped in prerouting for that client only
//   domain targets     -> nft set ub<N>_dyn holding the addresses those names resolve to: filled by dnsmasq (nftset=,
//                         dnsmasq-full >= 2.87) the moment it gets the answer, and by the harvester from the DNS query log
//                         (cached answers, older dnsmasq); dropped for that client only. On top of that, tunnelled (VPN)
//                         connections of that client are refused by xray from the sniffed TLS/HTTP name (source + domain
//                         rule), which also covers keyword: entries and clients that use their own DNS.
// The global blacklist (config block) wins: its domains never resolve for anybody.

// -> [ { idx, key, name, ips, match: [nft client matches], doms: [xray form], dnsdoms: [plain names], cidrs } ]
function ublock_targets(cfg) {
	let r = [];
	let global = bypass_split(cfg.block).domains;
	for (let s in cfg.ublocks) {
		let key, ips, mt;
		if (s.ip && match(s.ip, RE_IP)) {
			key = 'ip:' + s.ip;
			ips = [ s.ip ];
			mt = 'ip saddr ' + s.ip;
		} else if (s.mac && match(s.mac, RE_MAC)) {
			key = 'mac:' + lc(s.mac);
			ips = lease_ips(s.mac);
			mt = 'ether saddr ' + lc(s.mac);
		} else
			continue;
		let t = bypass_split(arr(s.target));
		if (!length(t.ips) && !length(t.domains))
			continue;
		let dnsdoms = [];
		for (let d in t.domains) {
			let m = match(d, /^(domain|full):(.+)$/);
			if (m && !(('domain:' + m[2]) in global) && !(d in global))
				push(dnsdoms, m[2]);
		}
		push(r, { idx: length(r) + 1, key: key, name: s.name || key, ips: ips, match: mt,
			doms: t.domains, dnsdoms: dnsdoms, cidrs: t.ips });
	}
	return r;
}

// dnsmasq applies only ONE nftset= line to a name (the longest matching domain), so a domain needed by several sets
// (exempted and blocked for someone, or blocked for two users) must appear in one line that lists all of them.
// -> { groups: [ { sets: [..], doms: [..] } ], sig: { set: "sorted domains" } }
function nftset_groups(cfg) {
	let need = {};
	let order = [];
	let add = (d, set) => {
		if (!need[d]) {
			need[d] = [];
			push(order, d);
		}
		if (!(set in need[d]))
			push(need[d], set);
	};
	let blocked = bypass_split(cfg.block).domains;
	for (let d in bypass_split(cfg.bypass).domains) {
		let m = match(d, /^(domain|full):(.+)$/);
		if (m && !(('domain:' + m[2]) in blocked))
			add(m[2], 'bypass_dyn');
	}
	for (let u in ublock_targets(cfg))
		for (let d in u.dnsdoms)
			add(d, 'ub' + u.idx + '_dyn');
	let groups = {}, gorder = [], sig = {};
	for (let d in order) {
		let k = join(',', sort(need[d]));
		if (!groups[k]) {
			groups[k] = [];
			push(gorder, k);
		}
		push(groups[k], d);
		for (let s in need[d])
			push(sig[s] || (sig[s] = []), d);
	}
	// sorted: reordering the configuration must not look like a change (that would flush the set)
	for (let s in keys(sig))
		sig[s] = join(' ', sort(sig[s]));
	return { groups: map(gorder, (k) => ({ sets: split(k, ','), doms: groups[k] })), sig: sig };
}

// ---------------------------------------------------------------- xray config

function ensure(o, k) {
	if (type(o[k]) != 'object')
		o[k] = {};
	return o[k];
}

function node_chain(node, main) {
	let chain;

	switch (mget(node, 'type', 'link')) {
	case 'ssh':
		chain = [ { protocol: 'socks', settings: { address: '127.0.0.1', port: mint(main, 'ssh_socks_port', 10809) } } ];
		break;
	case 'json': {
		let j = json(node.json);
		chain = (type(j) == 'array') ? j : [ j ];
		break;
	}
	default: {
		let r = parse_link(node.link);
		chain = [ r.outbound ];
		break;
	}
	}

	for (let i = 0; i < length(chain); i++) {
		delete chain[i].__warning;
		chain[i].tag = (i == 0) ? 'proxy' : 'hop-' + i;
		if (i > 0)
			ensure(ensure(chain[i - 1], 'streamSettings'), 'sockopt').dialerProxy = chain[i].tag;
	}
	return chain;
}

// xray has two ways to write an outbound's server, and no single one suits every version:
//   flat     settings.address/port/id ...    the only one since 26.12.22; what the link parser and the web UI edit
//   classic  settings.vnext / settings.servers   the only one before 25.10 (binaries from OpenWrt feeds, 22.03: 1.8.x)
// The version comes from $RUN/xray.version, which xguardd writes from the binary itself before it generates the config.
// Unknown = flat (the current xray). 25.10 - 26.11 read both; they keep getting the classic form they always got.
function xray_flat() {
	let v = match(readfile((getenv('XGUARD_RUN') || RUN) + '/xray.version') || '', /^Xray ([0-9]+)\.([0-9]+)/);
	return !v || int(v[1]) * 100 + int(v[2]) >= 2612;
}

// classic -> flat, for JSON nodes written the old way. One server with one user is all the flat form can say; anything
// else is left alone (xray then names the problem itself).
function flat_outbound(o) {
	let st = o.settings;
	if (type(st) != 'object')
		return o;
	let key = (st.vnext != null) ? 'vnext' : 'servers';
	let list = st[key];
	if (type(list) != 'array' || length(list) != 1 || type(list[0]) != 'object')
		return o;
	let users = list[0].users;
	if (users != null && (type(users) != 'array' || length(users) > 1))
		return o;
	let r = {};
	for (let src in [ st, list[0], users ? users[0] : null ])
		for (let k in keys(src || {}))
			if (!(k in [ key, 'users' ]))
				r[k] = src[k];
	o.settings = r;
	return o;
}

// flat -> classic, for older xray versions
function classic_outbound(o) {
	let st = o.settings;
	if (type(st) != 'object' || st.address == null || st.vnext != null || st.servers != null)
		return o;
	let srv = { address: st.address, port: st.port };
	let u = {};
	let rest = {};
	switch (o.protocol) {
	case 'vless':
	case 'vmess':
		for (let k in keys(st))
			if (!(k in [ 'address', 'port' ]))
				u[k] = st[k];
		if (u.flow === '')
			delete u.flow;
		srv.users = [ u ];
		o.settings = { vnext: [ srv ] };
		break;
	case 'trojan':
	case 'shadowsocks':
		for (let k in keys(st))
			if (!(k in [ 'address', 'port' ]))
				srv[k] = st[k];
		if (srv.flow === '')
			delete srv.flow;
		o.settings = { servers: [ srv ] };
		break;
	case 'socks':
	case 'http':
		for (let k in keys(st))
			if (!(k in [ 'address', 'port', 'user', 'pass' ]))
				rest[k] = st[k];
		if (st.user != null && st.user !== '')
			srv.users = [ { user: st.user, pass: st.pass || '' } ];
		rest.servers = [ srv ];
		o.settings = rest;
		break;
	}
	return o;
}

// plain IPv4 resolver outside the tunnel: the WAN's upstream (resolv.conf.auto), else bootstrap_dns
function local_dns(m) {
	for (let f in [ '/tmp/resolv.conf.d/resolv.conf.auto', '/tmp/resolv.conf.auto' ]) {
		for (let line in split(readfile(f) || '', '\n')) {
			let r = match(trim(line), /^nameserver[ 	]+([0-9.]+)$/);
			if (r && match(r[1], RE_IP) && !match(r[1], /^127\./))
				return r[1];
		}
	}
	for (let ip in split(trim(mget(m, 'bootstrap_dns', '1.1.1.1 8.8.8.8')), /[ ,]+/))
		if (match(ip, RE_IP))
			return ip;
	return '';
}

// One DNS server entry of dns_remote / dns_bypass:
//   1.1.1.1  1.1.1.1:5353  udp://1.1.1.1     plain DNS (an address only: there is nothing to look a name up with)
//   tcp://host[:port]                        DNS over TCP
//   https://host[:port][/path]               DNS over HTTPS (default path /dns-query)
// -> { proto: 'udp'|'tcp'|'https', host, port, path, named } (named = host is a name) or null when it is not valid.
// xray's "+local" forms are refused on purpose: they bypass the routing and would leak dns_remote outside the tunnel.
function parse_dns(entry) {
	let e = trim('' + entry);
	let proto, host, port, path = '';
	let m = match(e, /^(udp:\/\/)?([0-9.]+)([:#]([0-9]{1,5}))?$/);
	if (m) {
		proto = 'udp'; host = m[2]; port = m[4];
	}
	else if ((m = match(e, /^tcp:\/\/([A-Za-z0-9._-]+)(:([0-9]{1,5}))?$/)) != null) {
		proto = 'tcp'; host = m[1]; port = m[3];
	}
	else if ((m = match(e, /^https:\/\/([A-Za-z0-9._-]+)(:([0-9]{1,5}))?(\/[A-Za-z0-9._~\/%-]*)?$/)) != null) {
		proto = 'https'; host = m[1]; port = m[3]; path = m[4] || '/dns-query';
	}
	else
		return null;
	port = (port == null || port === '') ? (proto == 'https' ? 443 : 53) : int(port);
	if (port < 1 || port > 65535)
		return null;
	let named = !match(host, /^[0-9.]+$/);
	if (named ? !match(host, RE_HOST) : (index(host, '/') >= 0 || classify_bypass(host)?.kind != 'ip'))
		return null;
	return { proto: proto, host: host, port: port, path: path, named: named };
}

// main.dns_remote / main.dns_bypass: a uci list, or one option with entries separated by spaces or commas
function dns_words(v) {
	let r = [];
	for (let x in arr(v))
		for (let w in split(trim('' + x), /[ \t\r\n,]+/))
			if (w != '')
				push(r, w);
	return r;
}

function dns_list(m, key) {
	let r = [];
	for (let w in dns_words(m[key])) {
		let d = parse_dns(w);
		if (d)
			push(r, d);
		else
			warn(sprintf('xguard: ignoring invalid %s entry "%s"\n', key, w));
	}
	return r;
}

function is_private_ip(ip) {
	let o = map(split(ip, '.'), (x) => int(x));
	return o[0] == 10 || (o[0] == 192 && o[1] == 168) || (o[0] == 172 && o[1] >= 16 && o[1] <= 31)
		|| (o[0] == 169 && o[1] == 254) || (o[0] == 100 && o[1] >= 64 && o[1] <= 127);
}

// The direct DNS servers of the exempted domains (dns_bypass, else the WAN's own resolver).
//   list      parsed entries, in order
//   plain     true = plain DNS only: dnsmasq asks these servers itself, which works even while xray is down.
//             dnsmasq speaks nothing else, so with a tcp:// or https:// entry the whole list is left to xray
//             (asked in order, sent out directly); the exempted names then need xray to be running
//   internal  one of the configured servers has a private address (may answer with private addresses)
function bypass_dns(m) {
	let list = dns_list(m, 'dns_bypass');
	let internal = length(filter(list, (d) => !d.named && is_private_ip(d.host))) > 0;
	if (!length(list)) {
		let d = parse_dns(local_dns(m));
		if (d)
			push(list, d);
	}
	return { list: list, plain: length(filter(list, (d) => d.proto != 'udp')) == 0, internal: internal };
}

// xray's server object. Plain addresses use address + port (every xray version reads that; udp:// is recent).
function xray_dns(d, extra) {
	let o = {};
	if (d.proto == 'udp') {
		o.address = d.host;
		if (d.port != 53)
			o.port = d.port;
	}
	else
		o.address = d.proto + '://' + d.host + (d.port != (d.proto == 'https' ? 443 : 53) ? ':' + d.port : '') + d.path;
	for (let k in keys(extra || {}))
		o[k] = extra[k];
	return o;
}

// xray asks the servers of a list one after the other and waits 4 s for each: too long when a client gives up after
// about 5 s. All but the last one get 2 s.
function dns_wait(i, n) {
	return (i < n - 1) ? { timeoutMs: 2000 } : {};
}

function gen_xray(cfg, node) {
	let m = cfg.main;
	let bp = bypass_split(cfg.bypass);
	for (let b in bp.bad)
		warn(sprintf('xguard: ignoring invalid bypass entry "%s" (use IPv4/CIDR or a domain like example.com)\n', b));
	// domain rules can only match when xray sniffs the TLS SNI / HTTP Host / QUIC, so it is switched on for them
	let blk = bypass_split(cfg.block);
	for (let b in blk.bad)
		warn(sprintf('xguard: ignoring invalid blacklist entry "%s"\n', b));
	let ubs = filter(ublock_targets(cfg), (u) => length(u.doms) && length(u.ips));
	let sniff = (mget(m, 'sniffing', '0') == '1') || length(bp.domains) > 0 || length(blk.domains) > 0 || length(ubs) > 0;
	let sn = (protos) => sniff ? { enabled: true, destOverride: protos, routeOnly: true } : { enabled: false };
	let is_ssh = (mget(node, 'type', 'link') == 'ssh');

	let chain = node_chain(node, m);

	// The node's own host name must be resolved OUTSIDE the tunnel. While xguard is on, the router's resolver
	// (dnsmasq) forwards to xray, and xray would need the tunnel to look up the very host the tunnel runs on.
	// So: xray resolves these names itself, through a plain bootstrap DNS server that is routed 'direct'.
	let boot_hosts = [];
	let addr_of = (o) => {
		let st = o.settings || {};
		let list = [ st.address ];
		for (let v in (type(st.vnext) == 'array' ? st.vnext : []))
			push(list, v.address);
		for (let v in (type(st.servers) == 'array' ? st.servers : []))
			push(list, v.address);
		return filter(list, (a) => type(a) == 'string' && a != '' && !match(a, RE_IP) && index(a, ':') < 0);
	};
	for (let o in chain) {
		let names = addr_of(o);
		if (!length(names))
			continue;
		for (let a in names)
			push(boot_hosts, 'full:' + lc(a));
		ensure(ensure(o, 'streamSettings'), 'sockopt').domainStrategy = 'UseIPv4';
	}

	// a direct DNS server given by name (https://dns.example/...) needs the same: the router's resolver would send the
	// lookup of that name into the tunnel, or, when the name itself is exempted, back to this very server
	let bdns = length(bp.domains) ? bypass_dns(m) : { list: [] };
	let bdns_named = filter(bdns.list, (d) => d.named);
	for (let d in bdns_named)
		push(boot_hosts, 'full:' + lc(d.host));

	let rules = [
		{ type: 'field', inboundTag: [ 'dns-in' ], outboundTag: 'dns-out' }
	];
	// the blacklist wins over everything else, including the exempted domains below
	if (length(blk.domains))
		push(rules, { type: 'field', domain: blk.domains, outboundTag: 'block' });
	// per-user blacklists: only that client's tunnelled connections (the source address survives the redirect)
	for (let u in ubs)
		push(rules, { type: 'field', source: u.ips, domain: u.doms, outboundTag: 'block' });
	let dns_servers = [];
	if (length(boot_hosts)) {
		let boot_ips = filter(split(trim(mget(m, 'bootstrap_dns', '1.1.1.1 8.8.8.8')), /[ ,]+/), (x) => match(x, RE_IP));
		let tags = [];
		let k = 0;
		for (let ip in boot_ips) {
			let tag = 'dns-boot' + (k++);
			push(tags, tag);
			push(dns_servers, { tag: tag, address: ip, domains: boot_hosts, skipFallback: true });
		}
		if (length(tags))
			push(rules, { type: 'field', inboundTag: tags, outboundTag: 'direct' });
	}
	if (length(bp.domains)) {
		// bypassed domains must also be resolved outside the tunnel (geo-DNS), if the user gave a resolver for it
		// default: the router's own upstream (ISP) resolver, else the bootstrap DNS, so these domains keep
		// resolving - and working - even while the tunnel is down
		let tags = [];
		let n = length(bdns.list);
		for (let i = 0; i < n; i++) {
			let tag = 'dns-bypass' + (i ? i : '');
			push(tags, tag);
			push(dns_servers, xray_dns(bdns.list[i], { tag: tag, domains: bp.domains, skipFallback: true, ...dns_wait(i, n) }));
		}
		if (n)
			push(rules, { type: 'field', inboundTag: tags, outboundTag: length(bdns_named) ? 'direct-dns' : 'direct' });
		push(rules, { type: 'field', domain: bp.domains, outboundTag: 'direct' });
	}
	// through the tunnel; nothing valid configured = the default, never a resolver outside the tunnel
	let rdns = dns_list(m, 'dns_remote');
	if (!length(rdns))
		push(rdns, parse_dns('tcp://1.1.1.1'));
	for (let i = 0; i < length(rdns); i++) {
		// an SSH tunnel carries no UDP: ask the same server over TCP
		if (is_ssh && rdns[i].proto == 'udp')
			rdns[i].proto = 'tcp';
		push(dns_servers, xray_dns(rdns[i], dns_wait(i, length(rdns))));
	}
	// drop QUIC so browsers fall back to TCP quickly (always for nodes without UDP, i.e. ssh)
	if (is_ssh || mget(m, 'block_quic', '1') == '1')
		push(rules, { type: 'field', network: 'udp', port: '443', outboundTag: 'block' });

	let flat = xray_flat();
	for (let o in chain)
		flat ? flat_outbound(o) : classic_outbound(o);
	// Every socket xray itself opens carries SO_MARK 0xff, so that the rules for the router's own traffic
	// (main.router_mode vpn, see gen_nft) never send xray's connections back into xray.
	for (let o in chain)
		ensure(ensure(o, 'streamSettings'), 'sockopt').mark = 255;

	let conf = {
		log: { loglevel: mget(m, 'log_level', 'warning'), access: 'none', error: RUN + '/xray.log' },
		stats: {},
		metrics: { tag: 'metrics', listen: '127.0.0.1:' + mint(m, 'metrics_port', 11111) },
		policy: {
			levels: { '0': {
				handshake: 4, connIdle: 120, uplinkOnly: 2, downlinkOnly: 4, bufferSize: 32
			} },
			system: { statsOutboundUplink: true, statsOutboundDownlink: true }
		},
		dns: { servers: dns_servers, queryStrategy: 'UseIPv4' },
		inbounds: [
			{
				tag: 'redir', listen: '0.0.0.0', port: mint(m, 'redir_port', 12345),
				protocol: 'dokodemo-door',
				settings: { network: 'tcp', followRedirect: true },
				sniffing: sn([ 'http', 'tls' ])
			},
			{
				tag: 'tproxy', listen: '0.0.0.0', port: mint(m, 'tproxy_port', 12346),
				protocol: 'dokodemo-door',
				settings: { network: 'udp', followRedirect: true },
				streamSettings: { sockopt: { tproxy: 'tproxy' } },
				sniffing: sn([ 'quic' ])
			},
			{
				tag: 'dns-in', listen: '127.0.0.1', port: mint(m, 'dns_port', 15353),
				protocol: 'dokodemo-door',
				settings: { address: '1.1.1.1', port: 53, network: 'tcp,udp' }
			},
			{
				tag: 'socks-in', listen: '127.0.0.1', port: mint(m, 'socks_port', 10808),
				protocol: 'socks', settings: { auth: 'noauth', udp: true }
			}
		],
		outbounds: [
			...chain,
			{ tag: 'direct', protocol: 'freedom', streamSettings: { sockopt: { mark: 255 } } },
			...(length(bdns_named) ? [ { tag: 'direct-dns', protocol: 'freedom', streamSettings: { sockopt: { mark: 255, domainStrategy: 'UseIPv4' } } } ] : []),
			{ tag: 'block', protocol: 'blackhole' },
			{ tag: 'dns-out', protocol: 'dns' }
		],
		routing: { domainStrategy: 'AsIs', rules: rules },
		observatory: {
			subjectSelector: [ 'proxy' ],
			probeUrl: mget(m, 'probe_url', 'https://www.gstatic.com/generate_204'),
			probeInterval: mint(m, 'probe_interval', 10) + 's'
		}
	};

	return sprintf('%J', conf);
}

// ------------------------------------------------------------------ nftables

const DEFAULT_BYPASS = [
	'0.0.0.0/8', '10.0.0.0/8', '100.64.0.0/10', '127.0.0.0/8', '169.254.0.0/16',
	'172.16.0.0/12', '192.168.0.0/16', '224.0.0.0/4', '240.0.0.0/4'
];

function qlist(list) {
	return join(', ', map(list, (x) => sprintf('"%s"', x)));
}

function set_decl(name, typ, items, flags) {
	let s = '\tset ' + name + ' {\n\t\ttype ' + typ + '\n';
	if (flags)
		s += '\t\tflags ' + flags + '\n';
	if (length(items))
		s += '\t\telements = { ' + join(', ', items) + ' }\n';
	return s + '\t}\n';
}

function ip_num(ip) {
	let o = split(ip, '.');
	return int(o[0]) * 16777216 + int(o[1]) * 65536 + int(o[2]) * 256 + int(o[3]);
}

// is ip inside "a.b.c.d" or "a.b.c.d/n" ?
function in_net(ip, net) {
	let p = split(net, '/');
	let bits = (p[1] == null) ? 32 : int(p[1]);
	let size = 1;
	for (let i = bits; i < 32; i++)
		size *= 2;
	return int(ip_num(ip) / size) == int(ip_num(p[0]) / size);
}

// ---------------------------------------------------------- accounting + daily quotas
//
// Two traffic classes per client IP:
//   w = "whitelist": everything that does NOT enter the tunnel (bypass IPs/domains exempted by nftables, direct
//       devices/interfaces). Counted in the forward hook, between a LAN client and a WAN interface.
//   v = "vpn": connections xguard redirected to xray. They carry ct mark 0x58xxxxxx (set in the redirect/tproxy rule)
//       and are counted where they meet the router itself: input (client -> xray) and output (xray -> client).
// Per-destination bytes live in dynamic nft sets (pair_*: client . remote, cli_*: client totals) that xguardd's
// harvester reads every few seconds; quota users additionally get named counter/quota/limit objects, so that
// "daily allowance used up -> slow down" is enforced inside the kernel, with no polling delay.

function num(v) {
	let n = int(v);
	return (n == null || isnan(n) || n < 0) ? 0 : n;
}

// ceil(kbit/s / 8) as nft kbytes/second; 0 stays 0
function kbytes_rate(kbps) {
	let k = int(kbps / 8);
	return (kbps > 0 && k < 1) ? 1 : k;
}

// The default allowance (main.def_*) goes to every client that has no `config quota` of its own and is not an
// exception from the default policy:  default_mode direct -> exceptions are the VPN devices/interfaces (the default
// then has only the whitelist allowance);  default_mode vpn -> exceptions are the direct ones (both allowances).
function default_targets(cfg, covered) {
	let m = cfg.main;
	let vpn_mode = (mget(m, 'default_mode', 'direct') == 'vpn');
	let d = {
		w_mb: mint(m, 'def_wl_mb', 0), w_kbps: mint(m, 'def_wl_kbps', 64),
		v_mb: vpn_mode ? mint(m, 'def_vpn_mb', 0) : 0, v_kbps: mint(m, 'def_vpn_kbps', 64)
	};
	if (d.w_mb <= 0 && d.v_mb <= 0)
		return [];

	let exc_nets = [], exc_macs = [], exc_ifs = [];
	for (let dv in cfg.devices) {
		if (vpn_mode ? (dv.mode != 'direct') : (dv.mode == 'direct'))
			continue;
		if (dv.mac && match(dv.mac, RE_MAC)) {
			push(exc_macs, lc(dv.mac));
			for (let ip in lease_ips(dv.mac))
				push(exc_nets, ip);
		} else if (dv.ip && match(dv.ip, RE_IP))
			push(exc_nets, dv.ip);
	}
	for (let i in cfg.ifaces)
		if (i.mode == 'block' || i.mode == (vpn_mode ? 'direct' : 'vpn'))
			push(exc_ifs, i.name);

	let found = {};
	for (let c in known_clients())
		found[c.ip] = c;
	for (let ip in keys(found)) {
		let c = found[ip];
		let skip = (c.mac in exc_macs) || (c.dev in exc_ifs);
		for (let n in [ ...covered, ...exc_nets ])
			if (in_net(ip, n))
				skip = true;
		if (skip)
			delete found[ip];
	}
	// numeric order: the generated ruleset must not depend on the order the clients were discovered in
	let r = [];
	for (let ip in sort(keys(found), (a, b) => ip_num(a) - ip_num(b)))
		push(r, { key: 'ip:' + ip, name: ip, ips: [ ip ], dev: found[ip].dev, def: true,
			w_mb: d.w_mb, w_kbps: d.w_kbps, v_mb: d.v_mb, v_kbps: d.v_kbps });
	return r;
}

// -> [ { idx, key, name, ips, w_mb, w_kbps, v_mb, v_kbps[, def] } ]   (idx = 1.. is part of the nft object names)
function quota_targets(cfg) {
	let r = [];
	let covered = [];
	for (let s in cfg.quotas) {
		let key, ips;
		if (s.ip && match(s.ip, RE_IP)) {
			key = 'ip:' + s.ip;
			ips = [ s.ip ];
		} else if (s.mac && match(s.mac, RE_MAC)) {
			key = 'mac:' + lc(s.mac);
			ips = lease_ips(s.mac);
		} else
			continue;
		for (let ip in ips)
			push(covered, ip);
		push(r, {
			idx: length(r) + 1, key: key, name: s.name || key, ips: ips,
			w_mb: mint(s, 'wl_mb', 0), w_kbps: mint(s, 'wl_kbps', 64),
			v_mb: mint(s, 'vpn_mb', 0), v_kbps: mint(s, 'vpn_kbps', 64)
		});
	}
	for (let t in default_targets(cfg, covered)) {
		t.idx = length(r) + 1;
		push(r, t);
	}
	return r;
}

function acct_parts(cfg, seeds) {
	let qs = quota_targets(cfg);
	let aset = (name, typ, size, tmo) =>
		sprintf('\tset %s {\n\t\ttype %s\n\t\tflags dynamic\n\t\tsize %d\n\t\ttimeout %s\n\t\tcounter\n\t}\n', name, typ, size, tmo);
	let sets = aset('pair_w', 'ipv4_addr . ipv4_addr', 4096, '5m') + aset('pair_v', 'ipv4_addr . ipv4_addr', 4096, '5m')
		+ aset('cli_w', 'ipv4_addr', 1024, '1d') + aset('cli_v', 'ipv4_addr', 1024, '1d');
	let objs = '', wf = '', vi = '', vo = '';
	let users = (seeds && type(seeds.users) == 'object') ? seeds.users : {};
	let clients = (seeds && type(seeds.clients) == 'object') ? seeds.clients : {};

	for (let q in qs) {
		// a client that has just come under the default allowance starts with what it already used today
		let sd = users[q.key] || (q.def ? clients[q.ips[0]] : null) || {};
		for (let c in [ 'w', 'v' ]) {
			let mb = q[c + '_mb'];
			let ks = kbytes_rate(q[c + '_kbps']);
			let used = num(sd[c]);
			objs += sprintf('\tcounter c%s%d { packets 0 bytes %d }\n', c, q.idx, used);
			if (mb > 0) {
				let qb = mb * 1048576;
				// "throttled" is only remembered for the allowance it was reached with: raising the limit frees the user
				objs += sprintf('\tquota q%s%d { over %d bytes used %d bytes }\n', c, q.idx, qb,
					(sd['t' + c] && sd['l' + c] == qb) ? qb : (used < qb ? used : qb));
				if (ks > 0)
					for (let d in [ 'u', 'd' ])
						objs += sprintf('\tlimit t%s%s%d { rate over %d kbytes/second burst %d kbytes }\n',
							c, d, q.idx, ks, ks < 64 ? 32 : int(ks / 2));
			}
			for (let ip in q.ips) {
				for (let d in [ 'u', 'd' ]) {
					let mt;
					if (c == 'w')
						mt = (d == 'u') ? 'iifname != @wan_ifs oifname @wan_ifs ip saddr ' + ip : 'iifname @wan_ifs oifname != @wan_ifs ip daddr ' + ip;
					else
						mt = (d == 'u') ? 'ip saddr ' + ip : 'ip daddr ' + ip;
					let r = '';
					if (mb > 0)
						r += sprintf('\t\t%s quota name "q%s%d"%s counter drop\n', mt, c, q.idx,
							ks > 0 ? sprintf(' limit name "t%s%s%d"', c, d, q.idx) : '');
					r += sprintf('\t\t%s counter name "c%s%d"\n', mt, c, q.idx);
					if (c == 'w')
						wf += r;
					else if (d == 'u')
						vi += r;
					else
						vo += r;
				}
			}
		}
	}

	let ch = '\tchain acct_fwd {\n\t\ttype filter hook forward priority -5; policy accept;\n' + wf;
	ch += '\t\tiifname != @wan_ifs oifname @wan_ifs update @pair_w { ip saddr . ip daddr }\n';
	ch += '\t\tiifname != @wan_ifs oifname @wan_ifs update @cli_w { ip saddr }\n';
	ch += '\t\tiifname @wan_ifs oifname != @wan_ifs update @pair_w { ip daddr . ip saddr }\n';
	ch += '\t\tiifname @wan_ifs oifname != @wan_ifs update @cli_w { ip daddr }\n\t}\n';
	ch += '\tchain acct_in {\n\t\ttype filter hook input priority -5; policy accept;\n';
	ch += '\t\tct mark & 0xff000000 != 0x58000000 return\n\t\tct direction != original return\n' + vi;
	ch += '\t\tupdate @pair_v { ip saddr . ct original ip daddr }\n\t\tupdate @cli_v { ip saddr }\n\t}\n';
	ch += '\tchain acct_out {\n\t\ttype filter hook output priority -5; policy accept;\n';
	ch += '\t\tct mark & 0xff000000 != 0x58000000 return\n\t\tct direction != reply return\n' + vo;
	ch += '\t\tupdate @pair_v { ip daddr . ct original ip daddr }\n\t\tupdate @cli_v { ip daddr }\n\t}\n';
	return { sets: sets, objs: objs, chains: ch, quotas: qs };
}

// seeds = { users: { "<key>": { w, v, tw, tv } } } restores today's usage after a reload/reboot; null = all zero
function gen_nft(cfg, seeds) {
	let m = cfg.main;

	if (!cfg.main.enabled)
		return null;
	let acct_on = (mget(m, 'accounting', '1') == '1');
	let ap = acct_on ? acct_parts(cfg, seeds) : null;
	// VPN-class connections are tagged in the conntrack mark (high byte) so both directions can be told apart later
	let ctm = acct_on ? ' ct mark set ct mark & 0x00ffffff | 0x58000000' : '';

	let vpn_if = [], block_if = [], direct_if = [], direct_ip = [], direct_mac = [], vpn_ip = [], vpn_mac = [];
	// global policy: 'direct' = nothing is proxied unless chosen (vpn interfaces / vpn devices);
	//                'vpn'    = every client (everything not coming from WAN) is proxied unless exempted (direct interfaces / direct devices)
	let dmode = (mget(m, 'default_mode', 'direct') == 'vpn') ? 'vpn' : 'direct';
	let wan = wan_ifaces(m);

	for (let i in cfg.ifaces) {
		if (i.mode == 'vpn')
			push(vpn_if, i.name);
		else if (i.mode == 'block')
			push(block_if, i.name);
		else if (i.mode == 'direct')
			push(direct_if, i.name);
	}
	for (let dv in cfg.devices) {
		let list = (dv.mode == 'direct') ? [ direct_ip, direct_mac ] : [ vpn_ip, vpn_mac ];
		if (dv.mac && match(dv.mac, RE_MAC))
			push(list[1], lc(dv.mac));
		else if (dv.ip && match(dv.ip, RE_IP))
			push(list[0], dv.ip);
	}

	let user_bypass = bypass_split(cfg.bypass).ips;		// domains are handled by xray, see gen_xray()
	let bypass = [ ...DEFAULT_BYPASS, ...user_bypass ];

	let rp = mint(m, 'redir_port', 12345);
	let tp = mint(m, 'tproxy_port', 12346);

	let o = 'table inet xguard\ndelete table inet xguard\ntable inet xguard {\n';
	o += set_decl('vpn_ifs', 'ifname', map(vpn_if, (x) => sprintf('"%s"', x)));
	o += set_decl('block_ifs', 'ifname', map(block_if, (x) => sprintf('"%s"', x)));
	o += set_decl('direct_ifs', 'ifname', map(direct_if, (x) => sprintf('"%s"', x)));
	o += set_decl('wan_ifs', 'ifname', map(wan, (x) => sprintf('"%s"', x)));
	o += set_decl('direct_ips', 'ipv4_addr', direct_ip, 'interval');
	o += set_decl('direct_macs', 'ether_addr', direct_mac);
	o += set_decl('vpn_ips', 'ipv4_addr', vpn_ip, 'interval');
	o += set_decl('vpn_macs', 'ether_addr', vpn_mac);
	o += set_decl('bypass4', 'ipv4_addr', bypass, 'interval\n\t\tauto-merge');
	o += set_decl('bypass_user', 'ipv4_addr', user_bypass, 'interval\n\t\tauto-merge');
	// Addresses of exempted domains. Filled by dnsmasq (config ipset -> nftset=) when it gets an answer from upstream,
	// and by the harvester from the query log (dnsmasq does not re-add cached answers). Kept alive while in use
	// (chain dyn_keep) and carried over a ruleset reload (seeds.dyn) - otherwise cached names would go via the tunnel.
	let dyn = (seeds && type(seeds.dyn) == 'array') ? filter(seeds.dyn, (x) => match(x, RE_IP)) : [];
	o += '\tset bypass_dyn {\n\t\ttype ipv4_addr\n\t\tflags dynamic,timeout\n\t\ttimeout 12h\n\t\tsize 8192\n'
		+ (length(dyn) ? '\t\telements = { ' + join(', ', dyn) + ' }\n' : '') + '\t}\n';
	// blacklist (IPv4/CIDR): dropped for every client before anything else can redirect or forward it.
	// Blacklisted domains are refused by dnsmasq (and by xray for tunnelled connections), see xguardd / gen_xray.
	let blocked_ips = bypass_split(cfg.block).ips;
	o += set_decl('block4', 'ipv4_addr', blocked_ips, 'interval\n\t\tauto-merge');
	// per-user blacklists, see ublock_targets(); prerouting = before the redirect to xray, so it covers VPN and direct
	let ub_rules = '';
	let ub_seed = (seeds && type(seeds.ub) == 'object') ? seeds.ub : {};
	for (let u in ublock_targets(cfg)) {
		if (length(u.cidrs)) {
			o += set_decl('ub' + u.idx + '_ip', 'ipv4_addr', u.cidrs, 'interval\n\t\tauto-merge');
			ub_rules += sprintf('\t\t%s ip daddr @ub%d_ip counter drop\n', u.match, u.idx);
		}
		if (length(u.doms)) {
			let sd = filter(type(ub_seed['ub' + u.idx + '_dyn']) == 'array' ? ub_seed['ub' + u.idx + '_dyn'] : [], (x) => match(x, RE_IP));
			o += sprintf('\tset ub%d_dyn {\n\t\ttype ipv4_addr\n\t\tflags dynamic,timeout\n\t\ttimeout 12h\n\t\tsize 4096\n%s\t}\n', u.idx,
				length(sd) ? '\t\telements = { ' + join(', ', sd) + ' }\n' : '');
			ub_rules += sprintf('\t\t%s ip daddr @ub%d_dyn counter drop\n', u.match, u.idx);
		}
	}
	o += '\tchain block_pre {\n\t\ttype filter hook prerouting priority -175; policy accept;\n'
		+ '\t\tfib daddr type local return\n\t\tiifname != @wan_ifs ip daddr @block4 counter drop\n' + ub_rules + '\t}\n';
	o += '\tchain dyn_keep {\n\t\ttype filter hook prerouting priority -170; policy accept;\n'
		+ '\t\tip daddr @bypass_dyn update @bypass_dyn { ip daddr timeout 12h }\n\t}\n';

	// per-user speed limits (policers: drop what exceeds the rate)
	let up_rules = '', down_rules = '', objs = '';
	let n = 0;
	for (let l in cfg.limits) {
		n++;
		let kb = (v) => { let r = int(v); return isnan(r) ? 0 : int(r / 8); };
		let up = kb(l.up), dn = kb(l.down);
		let up_m = [], dn_m = [];
		if (l.ip && match(l.ip, RE_IP)) {
			push(up_m, 'ip saddr ' + l.ip);
			push(dn_m, 'ip daddr ' + l.ip);
		} else if (l.mac && match(l.mac, RE_MAC)) {
			push(up_m, 'ether saddr ' + lc(l.mac));
			for (let ip in lease_ips(l.mac))
				push(dn_m, 'ip daddr ' + ip);
		} else if (l.iface && match(l.iface, RE_IFACE)) {
			push(up_m, sprintf('iifname "%s"', l.iface));
			push(dn_m, sprintf('oifname "%s"', l.iface));
		} else
			continue;

		if (up > 0) {
			objs += sprintf('\tlimit up%d {\n\t\trate over %d kbytes/second burst %d kbytes\n\t}\n', n, up, up < 64 ? 32 : int(up / 2));
			for (let x in up_m)
				up_rules += sprintf('\t\t%s limit name "up%d" counter drop\n', x, n);
		}
		if (dn > 0) {
			objs += sprintf('\tlimit down%d {\n\t\trate over %d kbytes/second burst %d kbytes\n\t}\n', n, dn, dn < 64 ? 32 : int(dn / 2));
			for (let x in dn_m)
				down_rules += sprintf('\t\t%s limit name "down%d" counter drop\n', x, n);
		}
	}
	o += objs;
	if (ap)
		o += ap.sets + ap.objs;

	let skip = '\t\tiifname @direct_ifs return\n\t\tip saddr @direct_ips return\n\t\tether saddr @direct_macs return\n';
	let vpn_match = (dmode == 'vpn') ? [ 'iifname != @wan_ifs' ] : [
		'iifname @vpn_ifs', 'ip saddr @vpn_ips', 'ether saddr @vpn_macs'
	];
	// blocked interfaces are never proxied: their traffic must reach the forward-hook drop untouched
	let noproxy = '\t\tiifname @block_ifs return\n';

	// kill-switch: anything from vpn/block clients that reaches FORWARD towards a wan interface is a leak
	o += '\tchain guard_fwd {\n\t\ttype filter hook forward priority -10; policy accept;\n' + skip;
	o += '\t\tiifname @block_ifs oifname @wan_ifs counter drop\n';
	// destinations the user explicitly exempted from the VPN are allowed to go out directly
	o += '\t\tip daddr @bypass_user return\n\t\tip daddr @bypass_dyn return\n';
	for (let v in vpn_match)
		o += '\t\t' + v + ' oifname @wan_ifs counter drop\n';
	o += '\t}\n';

	// TCP -> xray (redirect)
	o += '\tchain redir_tcp {\n\t\ttype nat hook prerouting priority -105; policy accept;\n' + skip;
	o += noproxy + '\t\tfib daddr type local return\n\t\tip daddr @bypass4 return\n\t\tip daddr @bypass_dyn return\n';
	for (let v in vpn_match)
		o += sprintf('\t\t%s meta l4proto tcp meta mark set %s%s redirect to :%d\n', v, MARK, ctm, rp);
	o += '\t}\n';

	// The router's own traffic (main.router_mode vpn): handled like a client of the default VPN policy.
	//   TCP: nat output redirect to xray's redirect inbound.
	//   UDP: a route-type output chain marks it, the policy route (table 100) sends it to lo, and tproxy_udp below
	//        picks it up in prerouting on lo (the same way a LAN client's UDP is picked up).
	// Skipped: xray's own sockets (SO_MARK 0xff), loopback/local destinations, and the bypass lists. The SSH helper
	// of an SSH node is not marked, so the nodes' addresses are skipped by IP (give SSH nodes an IP, not a name).
	let router_vpn = (mget(m, 'router_mode', 'direct') == 'vpn');
	let rskip = '';
	if (router_vpn) {
		let ssh_ips = [];
		for (let nd in cfg.nodes) {
			if (mget(nd, 'type', 'link') != 'ssh')
				continue;
			if (match(nd.host || '', RE_IP))
				push(ssh_ips, nd.host);
			else
				warn(sprintf('xguard: router_mode vpn: ssh node "%s" has a host name; the SSH connection itself would go through xray. Use its IP address.\n', nd.host || '?'));
		}
		// The direct DNS servers of the exempted domains (dns_bypass, else the WAN's own): dnsmasq asks them for those names
		// (server=/domain/<ip>), and that must really go out directly (servers xray asks need no rule: its sockets are marked). Through the tunnel it would not work at all with
		// an SSH node (no UDP) and would resolve to the VPN exit's view of the name with any other node.
		let dns_skip = '';
		if (length(bypass_split(cfg.bypass).domains)) {
			let b = bypass_dns(m);
			for (let d in (b.plain ? b.list : []))
				for (let p in [ 'udp', 'tcp' ])
					dns_skip += sprintf('\t\tip daddr %s %s dport %d return\n', d.host, p, d.port);
		}
		rskip = '\t\tmeta mark & 0x000000ff == 0x000000ff return\n\t\toifname "lo" return\n\t\tfib daddr type local return\n'
			+ '\t\tip daddr @bypass4 return\n\t\tip daddr @bypass_dyn return\n'
			+ dns_skip
			+ (length(ssh_ips) ? '\t\tip daddr { ' + join(', ', ssh_ips) + ' } return\n' : '');
		o += '\tchain router_tcp {\n\t\ttype nat hook output priority -100; policy accept;\n' + rskip
			+ sprintf('\t\tmeta l4proto tcp redirect to :%d\n\t}\n', rp);
		o += '\tchain router_udp {\n\t\ttype route hook output priority -150; policy accept;\n' + rskip
			+ sprintf('\t\tmeta nfproto ipv4 meta l4proto udp meta mark set %s\n\t}\n', MARK);
	}

	// UDP -> xray (tproxy)
	o += '\tchain tproxy_udp {\n\t\ttype filter hook prerouting priority -150; policy accept;\n';
	if (router_vpn)
		o += sprintf('\t\tiifname "lo" meta mark & 0xff000000 == %s meta nfproto ipv4 meta l4proto udp tproxy ip to :%d accept\n', MARK, tp);
	o += skip;
	o += noproxy + '\t\tfib daddr type local return\n\t\tip daddr @bypass4 return\n\t\tip daddr @bypass_dyn return\n';
	for (let v in vpn_match)
		o += sprintf('\t\t%s meta nfproto ipv4 meta l4proto udp meta mark set %s%s tproxy ip to :%d accept\n', v, MARK, ctm, tp);
	o += '\t}\n';

	o += '\tchain lim_up {\n\t\ttype filter hook prerouting priority -160; policy accept;\n' + up_rules + '\t}\n';
	o += '\tchain lim_down {\n\t\ttype filter hook postrouting priority 0; policy accept;\n' + down_rules + '\t}\n';
	if (ap)
		o += ap.chains;
	o += '}\n';
	return o;
}

// Minimal ruleset used when the full one cannot be loaded (e.g. missing kernel module):
// keeps the kill-switch (drop vpn/block clients towards wan) and nothing else.
function gen_lockdown(cfg) {
	if (!cfg.main.enabled)
		return null;

	let vpn_if = [], block_if = [], direct_if = [], vpn_ip = [], vpn_mac = [], direct_ip = [], direct_mac = [];
	let dmode = (mget(cfg.main, 'default_mode', 'direct') == 'vpn') ? 'vpn' : 'direct';
	let wan = wan_ifaces(cfg.main);
	for (let i in cfg.ifaces) {
		if (i.mode == 'vpn')
			push(vpn_if, sprintf('"%s"', i.name));
		else if (i.mode == 'block')
			push(block_if, sprintf('"%s"', i.name));
		else if (i.mode == 'direct')
			push(direct_if, sprintf('"%s"', i.name));
	}
	for (let dv in cfg.devices) {
		let list = (dv.mode == 'direct') ? [ direct_ip, direct_mac ] : [ vpn_ip, vpn_mac ];
		if (dv.mac && match(dv.mac, RE_MAC))
			push(list[1], lc(dv.mac));
		else if (dv.ip && match(dv.ip, RE_IP))
			push(list[0], dv.ip);
	}

	let o = 'table inet xguard\ndelete table inet xguard\ntable inet xguard {\n';
	o += set_decl('direct_ifs', 'ifname', direct_if);
	o += set_decl('vpn_ifs', 'ifname', vpn_if);
	o += set_decl('block_ifs', 'ifname', block_if);
	o += set_decl('wan_ifs', 'ifname', map(wan, (x) => sprintf('"%s"', x)));
	o += set_decl('direct_ips', 'ipv4_addr', direct_ip, 'interval');
	o += set_decl('direct_macs', 'ether_addr', direct_mac);
	o += set_decl('vpn_ips', 'ipv4_addr', vpn_ip, 'interval');
	o += set_decl('vpn_macs', 'ether_addr', vpn_mac);
	o += '\tchain guard_fwd {\n\t\ttype filter hook forward priority -10; policy accept;\n';
	o += '\t\tiifname @direct_ifs return\n\t\tip saddr @direct_ips return\n\t\tether saddr @direct_macs return\n';
	o += '\t\tiifname @block_ifs oifname @wan_ifs counter drop\n';
	o += (dmode == 'vpn') ? '\t\tiifname != @wan_ifs oifname @wan_ifs counter drop\n' : '\t\tiifname @vpn_ifs oifname @wan_ifs counter drop\n';
	o += '\t\tip saddr @vpn_ips oifname @wan_ifs counter drop\n';
	o += '\t\tether saddr @vpn_macs oifname @wan_ifs counter drop\n';
	o += '\t}\n}\n';
	return o;
}

// ------------------------------------------------------------------- health

// text of http://127.0.0.1:<metrics>/debug/vars  ->  { known, alive, delay, up, down }
// xray (26.x) exposes:  observatory.<tag> = { delay, outbound_tag, last_error_reason, [alive:true] }
//                       stats.outbound.<tag> = { uplink, downlink }
// A dead outbound has NO "alive" key and delay 99999999.
function parse_vars(txt) {
	let r = { known: false, alive: false, delay: 0, up: 0, down: 0 };
	let j;
	try { j = json(txt); } catch (e) { return r; }
	if (type(j) != 'object')
		return r;

	let obs = j.observatory;
	if (type(obs) == 'object' && type(obs.proxy) == 'object') {
		r.known = true;
		r.alive = (obs.proxy.alive == true);
		r.delay = r.alive ? (obs.proxy.delay || 0) : 0;
	}
	let st = j.stats;
	if (type(st) == 'object' && type(st.outbound) == 'object' && type(st.outbound.proxy) == 'object') {
		r.up = st.outbound.proxy.uplink || 0;
		r.down = st.outbound.proxy.downlink || 0;
	}
	return r;
}

export { aslice, xg_cursor, mem_total_kb, mem_limits, xray_arch, xray_storage, xray_bin, wan_ifaces, ublock_targets, nftset_groups, local_dns, parse_dns, dns_words, bypass_dns, classify_bypass, bypass_split, load_config, ordered_nodes, node_by_id, node_chain, gen_xray, gen_nft, gen_lockdown, parse_vars, quota_targets, num, known_clients, in_net, ip_num };
