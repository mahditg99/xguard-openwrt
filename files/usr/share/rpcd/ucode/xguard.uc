'use strict';

// rpcd plugin: ubus object "xguard" used by the web UI (/www/xguard) via uhttpd's /ubus endpoint.
// Authentication/ACL is handled by rpcd (root login, see /usr/share/rpcd/acl.d/xguard.json).

import { cursor } from 'uci';
import { readfile, writefile, lsdir, stat, popen, open, unlink, mkdir } from 'fs';
import { parse_link } from '/usr/lib/xguard/links.uc';
import { load_config, classify_bypass, parse_dns, dns_words, xg_cursor, xray_bin, xray_storage, xray_arch, wan_ifaces, mem_limits, aslice } from '/usr/lib/xguard/core.uc';
import { report } from '/usr/lib/xguard/acctlib.uc';

const RUN = '/tmp/xguard';
const UPD = '/tmp/xguard-update';
const UPDATE = '/usr/libexec/xguard/update';
const KEY = '/etc/xguard/id_ed25519';

function cur() {
	return xg_cursor();
}
const MAIN_KEYS = [
	'enabled', 'node', 'log_level', 'probe_url', 'probe_interval', 'fail_threshold',
	'mem_limit', 'rss_kill', 'sniffing', 'block_quic', 'default_mode', 'router_mode',
	'accounting', 'reset_time', 'tz_offset', 'acct_days',
	'def_wl_mb', 'def_wl_kbps', 'def_vpn_mb', 'def_vpn_kbps', 'xray_storage', 'xray_path'
];
const QUOTA_KEYS = [ 'name', 'ip', 'mac', 'wl_mb', 'wl_kbps', 'vpn_mb', 'vpn_kbps' ];
const RE_MAC = /^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$/;
const RE_IP4 = /^[0-9]{1,3}(\.[0-9]{1,3}){3}(\/[0-9]{1,2})?$/;
const MAIN_LISTS = [ 'source', 'wan_if' ];
const DNS_LISTS = [ 'dns_remote', 'dns_bypass' ];	// lists too, but also read as one option (before 3.1)
const NODE_TYPES = [ 'link', 'json', 'ssh' ];
const IFACE_MODES = [ 'vpn', 'direct', 'block' ];

function kv(path) {
	let r = {};
	for (let line in split(readfile(path) || '', '\n')) {
		let i = index(line, '=');
		if (i > 0)
			r[substr(line, 0, i)] = substr(line, i + 1);
	}
	return r;
}

function num(v) {
	let n = int(v);
	return (type(n) == 'double' && n != n) ? 0 : n;
}

function meminfo() {
	let r = {};
	for (let line in split(readfile('/proc/meminfo') || '', '\n')) {
		let f = match(line, /^([A-Za-z_()]+):\s+([0-9]+)/);
		if (f)
			r[f[1]] = num(f[2]);
	}
	return r;
}

function sh_out(cmd) {
	let p = popen(cmd + ' 2>/dev/null', 'r');
	if (!p)
		return '';
	let t = p.read('all') || '';
	p.close();
	return trim(t);
}

// free kB on the file system that holds (or would hold) path
function free_kb(path) {
	while (path != '/' && path != '' && !stat(path))
		path = replace(path, /\/[^\/]*$/, '') || '/';
	let f = match(sh_out("df -k '" + path + "' | awk 'NR > 1 { v = $(NF - 2) } END { print v }'"), /^[0-9]+$/);
	return f ? int(f[0]) : -1;
}

function status() {
	let st = kv(RUN + '/state');
	let mi = meminfo();
	let cfg = load_config();
	let nodes = [];
	for (let n in cfg.nodes)
		push(nodes, { id: n['.name'], name: n.name || n['.name'], type: n.type || 'link' });
	let storage = xray_storage(cfg.main);
	let bin = (st.xray_bin && st.xray_storage == storage) ? st.xray_bin : xray_bin(cfg.main);
	let flash_bin = xray_bin(cfg.main, 'flash');
	let rel = kv('/etc/openwrt_release');
	let lim = mem_limits(cfg.main);
	let xray = stat(bin);
	if (xray) {
		// the state file is stale while the supervisor is idle, so ask the binary itself
		let p = popen("'" + bin + "' version 2>/dev/null | head -n1");
		if (p) {
			let v = trim(p.read('all') || '');
			p.close();
			if (v != '')
				st.xray_version = v;
		}
	}
	return {
		state: st,
		running: (st.status != null && st.status != 'disabled'),
		enabled: cfg.main.enabled,
		preferred: cfg.main.node || '',
		nodes: nodes,
		xray_present: (xray != null),
		xray_size: xray ? xray.size : 0,
		xray_bin: bin,
		xray_storage: storage,
		xray_where: st.xray_where || storage,
		xray_arch: xray_arch(),
		system_xray: stat(cfg.main.xray_path || '/usr/bin/xray') ? (cfg.main.xray_path || '/usr/bin/xray') : '',
		flash_free_kb: free_kb(replace(flash_bin, /\/[^\/]*$/, '')),
		tmp_free_kb: free_kb('/tmp'),
		wan_detected: wan_ifaces({}),
		wan_used: wan_ifaces(cfg.main),
		dnsmasq_nftset: (index(sh_out('dnsmasq --version | head -n2'), 'nftset') >= 0 && index(sh_out('dnsmasq --version | head -n2'), 'no-nftset') < 0),
		mem_limit: lim.limit, rss_kill: lim.kill,
		pkg_format: stat('/etc/apk') ? 'apk' : 'ipk',
		version: trim(replace(readfile('/etc/xguard.version') || '', /^xguard\s*/, '')),
		openwrt: trim(replace(rel.DISTRIB_DESCRIPTION || '', /'/g, '')),
		board: trim(readfile('/tmp/sysinfo/model') || ''),
		mem_total_kb: mi.MemTotal || 0,
		mem_avail_kb: mi.MemAvailable || 0,
		swap_total_kb: mi.SwapTotal || 0,
		swap_free_kb: mi.SwapFree || 0,
		tmp_used_kb: 0,
		loadavg: trim(readfile('/proc/loadavg') || ''),
		time: time()
	};
}

function get_config() {
	let c = cur();
	let out = { main: {}, nodes: [], ifaces: [], devices: [], bypass: [], block: [], limits: [], quotas: [], ublocks: [] };
	c.foreach('xguard', 'main', (s) => {
		for (let k in MAIN_KEYS)
			if (s[k] != null)
				out.main[k] = s[k];
		for (let k in MAIN_LISTS)
			out.main[k] = (type(s[k]) == 'array') ? s[k] : (s[k] ? [ s[k] ] : []);
		for (let k in DNS_LISTS)
			out.main[k] = dns_words(s[k]);
	});
	c.foreach('xguard', 'node', (s) => {
		push(out.nodes, {
			id: s['.name'], name: s.name || '', type: s.type || 'link', enabled: s.enabled != '0',
			link: s.link || '', json: s.json || '', host: s.host || '', port: s.port || '22',
			user: s.user || 'root', password: s.password || ''
		});
	});
	c.foreach('xguard', 'iface', (s) => { push(out.ifaces, { name: s.name, mode: s.mode }); });
	c.foreach('xguard', 'device', (s) => { push(out.devices, { mac: s.mac || '', ip: s.ip || '', mode: s.mode || 'direct' }); });
	c.foreach('xguard', 'bypass', (s) => {
		for (let x in (type(s.cidr) == 'array' ? s.cidr : (s.cidr ? [ s.cidr ] : [])))
			push(out.bypass, x);
	});
	c.foreach('xguard', 'limit', (s) => {
		push(out.limits, { name: s.name || '', ip: s.ip || '', mac: s.mac || '', iface: s.iface || '', down: s.down || '0', up: s.up || '0' });
	});
	c.foreach('xguard', 'block', (s) => {
		for (let x in (type(s.target) == 'array' ? s.target : (s.target ? [ s.target ] : [])))
			push(out.block, x);
	});
	c.foreach('xguard', 'quota', (s) => {
		let q = {};
		for (let k in QUOTA_KEYS)
			q[k] = s[k] || '';
		push(out.quotas, q);
	});
	c.foreach('xguard', 'ublock', (s) => {
		push(out.ublocks, { name: s.name || '', ip: s.ip || '', mac: s.mac || '', enabled: s.enabled != '0',
			target: (type(s.target) == 'array') ? s.target : (s.target ? [ s.target ] : []) });
	});
	return out;
}

function clean_sections(c, typ) {
	let ids = [];
	c.foreach('xguard', typ, (s) => { push(ids, s['.name']); });
	for (let id in ids)
		c.delete('xguard', id);
}

function validate_node(n) {
	let t = n.type || 'link';
	if (!(t in NODE_TYPES))
		die('node type must be link, json or ssh');
	if (t == 'link') {
		let r = parse_link(n.link || '');
		return r.name;
	}
	if (t == 'json') {
		let j = json(n.json || '');
		if (type(j) != 'object' && type(j) != 'array')
			die('json node must be an xray outbound object or an array of them');
	}
	if (t == 'ssh' && (!n.host || !n.user))
		die('ssh node needs host and user');
	return null;
}

function save_config(req) {
	let d = req.args.config;
	if (type(d) != 'object')
		return { error: 'config object required' };

	try {
		// validate everything first, write afterwards
		for (let n in (d.nodes || [])) {
			try { validate_node(n); }
			catch (e) { die(sprintf('node "%s": %s', n.name || n.id || '?', e)); }
		}
		for (let i in (d.ifaces || []))
			if (!match(i.name || '', /^[A-Za-z0-9_.@:+-]{1,15}$/) || !(i.mode in IFACE_MODES))
				die('bad interface entry: ' + i.name);
		for (let v in (d.devices || []))
			if (!match(v.mac || '', /^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$/) && !match(v.ip || '', /^[0-9.]+(\/[0-9]+)?$/))
				die('device needs a valid mac or ip');
		for (let b in (d.bypass || []))
			if (!classify_bypass(b))
				die('bad bypass entry: ' + b + ' (IPv4/CIDR or a domain such as example.com)');
		for (let b in (d.block || []))
			if (!classify_bypass(b))
				die('bad blacklist entry: ' + b + ' (IPv4/CIDR or a domain such as example.com)');
		for (let q in (d.quotas || [])) {
			if (!match(q.mac || '', /^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$/) && !match(q.ip || '', /^[0-9]{1,3}(\.[0-9]{1,3}){3}(\/[0-9]{1,2})?$/))
				die('quota "' + (q.name || '?') + '" needs a valid IP or MAC');
			for (let k in [ 'wl_mb', 'wl_kbps', 'vpn_mb', 'vpn_kbps' ])
				if (q[k] != null && q[k] !== '' && !match('' + q[k], /^[0-9]{1,9}$/))
					die('quota "' + (q.name || '?') + '": ' + k + ' must be a whole number (0 = unlimited / cut off)');
		}
		for (let k in [ 'def_wl_mb', 'def_wl_kbps', 'def_vpn_mb', 'def_vpn_kbps' ])
			if (d.main && d.main[k] != null && d.main[k] !== '' && !match('' + d.main[k], /^[0-9]{1,9}$/))
				die(k + ' must be a whole number');
		if (d.main && d.main.reset_time != null && d.main.reset_time !== '' && !match('' + d.main.reset_time, /^([01]?[0-9]|2[0-3]):[0-5][0-9]$/))
			die('reset_time must look like 00:00');
		if (d.main && d.main.tz_offset != null && d.main.tz_offset !== '' && !match('' + d.main.tz_offset, /^-?[0-9]{1,3}$/))
			die('tz_offset is minutes from UTC, e.g. 210 for Tehran');
		if (d.main && d.main.default_mode && !(d.main.default_mode in [ 'vpn', 'direct' ]))
			die('default_mode must be vpn or direct');
		for (let k in DNS_LISTS)
			for (let w in dns_words(d.main ? d.main[k] : null))
				if (!parse_dns(w))
					die('bad ' + k + ' entry: ' + w + ' (examples: 1.1.1.1  tcp://1.1.1.1  https://1.1.1.1/dns-query)');
		if (d.main && d.main.xray_storage && !(d.main.xray_storage in [ 'ram', 'flash', 'system' ]))
			die('xray_storage must be ram, flash or system');
		if (d.main && d.main.xray_path && !match('' + d.main.xray_path, /^\/[A-Za-z0-9._\/-]+$/))
			die('xray_path must be an absolute path');
		for (let k in [ 'mem_limit', 'rss_kill' ])
			if (d.main && d.main[k] != null && d.main[k] !== '' && !match('' + d.main[k], /^[0-9]{1,5}$/))
				die(k + ' must be a whole number of MiB (empty = automatic)');
		for (let w in ((d.main && type(d.main.wan_if) == 'array') ? d.main.wan_if : []))
			if (!match(w, /^[A-Za-z0-9_.@:+-]{1,15}$/))
				die('bad WAN interface: ' + w);
		for (let u in (d.ublocks || [])) {
			if (!match(u.mac || '', RE_MAC) && !match(u.ip || '', RE_IP4))
				die('blocked user "' + (u.name || '?') + '" needs a valid IP or MAC');
			for (let t in (type(u.target) == 'array' ? u.target : []))
				if (!classify_bypass(t))
					die('blocked user "' + (u.name || '?') + '": bad entry ' + t + ' (IPv4/CIDR or a domain such as example.com)');
		}

		let c = cur();
		if (!c.get('xguard', 'main'))
			c.set('xguard', 'main', 'main');

		for (let k in MAIN_KEYS)
			if (d.main && d.main[k] != null) {
				if (d.main[k] === '')
					c.delete('xguard', 'main', k);	// empty = default (e.g. automatic memory limits)
				else
					c.set('xguard', 'main', k, '' + d.main[k]);
			}
		for (let k in MAIN_LISTS) {
			if (d.main && type(d.main[k]) == 'array') {
				if (length(d.main[k]))
					c.set('xguard', 'main', k, filter(d.main[k], (x) => x != ''));
				else
					c.delete('xguard', 'main', k);
			}
		}

		for (let k in DNS_LISTS) {
			if (!d.main || d.main[k] == null)
				continue;
			c.delete('xguard', 'main', k);	// it may be an option: a list replaces it
			let w = dns_words(d.main[k]);
			if (length(w))
				c.set('xguard', 'main', k, w);
		}

		if (d.nodes != null) {
			clean_sections(c, 'node');
			let n_i = 0;
			for (let n in d.nodes) {
				let id = match(n.id || '', /^[A-Za-z0-9_]+$/) ? n.id : sprintf('n%d_%d', time(), n_i++);
				c.set('xguard', id, 'node');
				c.set('xguard', id, 'type', n.type || 'link');
				c.set('xguard', id, 'enabled', (n.enabled === false) ? '0' : '1');
				let nm = n.name;
				if (!nm && (n.type || 'link') == 'link') {
					try { nm = parse_link(n.link).name; } catch (e) {}
				}
				c.set('xguard', id, 'name', nm || id);
				for (let k in [ 'link', 'json', 'host', 'port', 'user', 'password' ])
					if (n[k] != null && n[k] !== '')
						c.set('xguard', id, k, '' + n[k]);
			}
		}
		if (d.ifaces != null) {
			clean_sections(c, 'iface');
			for (let i in d.ifaces) {
				let id = c.add('xguard', 'iface');
				c.set('xguard', id, 'name', i.name);
				c.set('xguard', id, 'mode', i.mode);
			}
		}
		if (d.devices != null) {
			clean_sections(c, 'device');
			for (let v in d.devices) {
				let id = c.add('xguard', 'device');
				if (v.mac)
					c.set('xguard', id, 'mac', lc(v.mac));
				else
					c.set('xguard', id, 'ip', v.ip);
				c.set('xguard', id, 'mode', v.mode == 'vpn' ? 'vpn' : 'direct');
			}
		}
		if (d.bypass != null) {
			clean_sections(c, 'bypass');
			if (length(d.bypass)) {
				let id = c.add('xguard', 'bypass');
				c.set('xguard', id, 'cidr', d.bypass);
			}
		}
		if (d.block != null) {
			clean_sections(c, 'block');
			if (length(d.block)) {
				let id = c.add('xguard', 'block');
				c.set('xguard', id, 'target', d.block);
			}
		}
		if (d.limits != null) {
			clean_sections(c, 'limit');
			for (let l in d.limits) {
				let id = c.add('xguard', 'limit');
				for (let k in [ 'name', 'ip', 'mac', 'iface', 'down', 'up' ])
					if (l[k] != null && l[k] !== '')
						c.set('xguard', id, k, '' + l[k]);
			}
		}
		if (d.quotas != null) {
			clean_sections(c, 'quota');
			for (let q in d.quotas) {
				let id = c.add('xguard', 'quota');
				for (let k in QUOTA_KEYS) {
					if (q[k] == null || q[k] === '')
						continue;
					if (k == 'mac')
						c.set('xguard', id, k, lc('' + q[k]));
					else if (k == 'ip' && q.mac)
						continue;
					else
						c.set('xguard', id, k, '' + q[k]);
				}
			}
		}
		if (d.ublocks != null) {
			clean_sections(c, 'ublock');
			for (let u in d.ublocks) {
				let tg = filter(type(u.target) == 'array' ? u.target : [], (x) => x != '');
				let id = c.add('xguard', 'ublock');
				if (u.name)
					c.set('xguard', id, 'name', '' + u.name);
				if (u.mac)
					c.set('xguard', id, 'mac', lc('' + u.mac));
				else
					c.set('xguard', id, 'ip', '' + u.ip);
				c.set('xguard', id, 'enabled', (u.enabled === false) ? '0' : '1');
				if (length(tg))
					c.set('xguard', id, 'target', tg);
			}
		}
		c.save('xguard');
		// OpenWrt 22.03's ucode refuses commit(<package>) ("Invalid argument"); only xguard is loaded in this cursor
		if (!c.commit('xguard') && !c.commit())
			die('could not write /etc/config/xguard: ' + c.error());
	} catch (e) {
		return { error: '' + e };
	}
	return { ok: true };
}

// the SSH key xguard uses for SSH nodes and ssh:// sources: only the public half ever leaves the router
function key_info() {
	if (!stat(KEY))
		return { exists: false, path: KEY };
	let pub = sh_out("ssh-keygen -y -f '" + KEY + "' </dev/null");
	if (!match(pub, /^ssh-|^ecdsa-|^sk-/))
		return { exists: true, path: KEY, error: 'the key cannot be read (passphrase-protected or damaged)' };
	writefile(KEY + '.pub', pub + '\n');
	let fp = sh_out("ssh-keygen -l -f '" + KEY + ".pub'");     // "256 SHA256:... comment (ED25519)"
	let f = match(fp, /^([0-9]+) ([^ ]+) .*\(([A-Za-z0-9-]+)\)$/);
	return { exists: true, path: KEY, public: pub, bits: f ? int(f[1]) : 0, fingerprint: f ? f[2] : '', type: f ? f[3] : '' };
}

function sh_read(path, lines) {
	let t = readfile(path) || '';
	let a = split(t, '\n');
	return join('\n', aslice(a, -lines));
}

const methods = {
	status: {
		call: function() {
			return status();
		}
	},
	get_config: {
		call: function() {
			return get_config();
		}
	},
	save_config: {
		args: { config: {} },
		call: function(req) {
			return save_config(req);
		}
	},
	command: {
		args: { cmd: 'restart' },
		call: function(req) {
			if (!(req.args.cmd in [ 'restart', 'next', 'update-xray' ]))
				return { error: 'unknown command' };
			writefile(RUN + '/cmd', req.args.cmd);
			return { ok: true };
		}
	},
	test_link: {
		args: { link: '' },
		call: function(req) {
			try {
				let r = parse_link(req.args.link);
				return { ok: true, name: r.name, protocol: r.outbound.protocol,
					address: r.outbound.settings.address, port: r.outbound.settings.port,
					network: r.outbound.streamSettings ? r.outbound.streamSettings.network : 'tcp',
					security: r.outbound.streamSettings ? (r.outbound.streamSettings.security || 'none') : 'none' };
			} catch (e) {
				return { error: '' + e };
			}
		}
	},
	// turn a share link into the equivalent raw xray outbound (to edit fragment, fingerprint, mtu, ...)
	link_to_json: {
		args: { link: '' },
		call: function(req) {
			try {
				let r = parse_link(req.args.link);
				delete r.outbound.__warning;
				return { ok: true, name: r.name, json: sprintf('%.2J', r.outbound) };
			} catch (e) {
				return { error: '' + e };
			}
		}
	},
	// per-client / per-site traffic of today (or of a stored day), quota usage
	usage: {
		args: { day: '' },
		call: function(req) {
			let day = req.args.day;
			return report((day && match(day, /^[0-9]{8}$/)) ? day : null);
		}
	},
	// zero the daily usage of one quota user ("ip:1.2.3.4", "mac:aa:..") or of everybody ("all")
	usage_reset: {
		args: { key: 'all' },
		call: function(req) {
			let key = req.args.key || 'all';
			if (key != 'all' && !match(key, /^(ip|mac):[0-9a-fA-F.:\/]+$/))
				return { error: 'bad key' };
			system("flock /tmp/xguard/acct.lock ucode /usr/lib/xguard/acct.uc reset '" + key + "' >/dev/null 2>&1", 20000);
			return { ok: true };
		}
	},
	// forget the stored reports (quota usage stays)
	usage_clear: {
		call: function() {
			system('flock /tmp/xguard/acct.lock ucode /usr/lib/xguard/acct.uc clear >/dev/null 2>&1', 20000);
			return { ok: true };
		}
	},
	// ---- self-update (see /usr/libexec/xguard/update) ----
	// ask GitHub for the latest release; the answer says whether it is newer than the installed version
	update_check: {
		call: function() {
			let p = popen("'" + UPDATE + "' check 2>/dev/null");
			let t = p ? trim(p.read('all') || '') : '';
			if (p)
				p.close();
			try {
				return json(t);
			} catch (e) {
				return { error: 'no answer from the update helper' };
			}
		}
	},
	// start the update in the background: source "github" (latest release) or "file" (the uploaded package)
	update_start: {
		args: { source: 'github' },
		call: function(req) {
			if (!(req.args.source in [ 'github', 'file' ]))
				return { error: 'unknown source' };
			mkdir(UPD);
			// own session: the package's post-install script restarts rpcd, which must not take the update with it
			system("if command -v setsid >/dev/null 2>&1; then setsid '" + UPDATE + "' run " + req.args.source + " >/dev/null 2>&1 & "
				+ "else '" + UPDATE + "' run " + req.args.source + " >/dev/null 2>&1 & fi");
			return { ok: true };
		}
	},
	update_status: {
		call: function() {
			let st = trim(readfile(UPD + '/state') || '');
			let pid = trim(readfile(UPD + '/pid') || '');
			if (st == 'running' && !(pid != '' && stat('/proc/' + pid)))
				st = 'error';
			return { state: st, msg: trim(readfile(UPD + '/msg') || ''), log: sh_read(UPD + '/log', 40),
				time: (stat(UPD + '/state') || {}).mtime || 0, now: time() };
		}
	},
	// the web UI sends a package in pieces (base64): ubus requests are small
	update_upload: {
		args: { data: '', first: false, name: '' },
		call: function(req) {
			let a = req.args;
			let is_apk = (system("test -d /etc/apk && command -v apk >/dev/null 2>&1") == 0);
			let f = UPD + '/upload.' + (is_apk ? 'apk' : 'ipk');
			if (a.first) {
				mkdir(UPD);
				unlink(f);
				writefile(UPD + '/upload.name', replace('' + a.name, /[^A-Za-z0-9._~+-]/g, '_'));
				if (!match('' + a.name, is_apk ? /\.apk$/ : /\.ipk$/))
					return { error: is_apk ? 'this router uses apk: choose an xguard-*.apk file' : 'this router uses opkg: choose an xguard_*.ipk file' };
			}
			let bin = b64dec('' + a.data);
			if (bin == null)
				return { error: 'bad data' };
			let sz = (stat(f) || {}).size || 0;
			if (sz + length(bin) > 3 * 1024 * 1024)
				return { error: 'file too large for an xguard package' };
			let fh = open(f, 'a');
			if (!fh)
				return { error: 'cannot write ' + f };
			fh.write(bin);
			fh.close();
			return { ok: true, size: sz + length(bin) };
		}
	},
	ssh_key: {
		call: function() {
			return key_info();
		}
	},
	// create a new key pair (an existing one is replaced only with force)
	ssh_key_generate: {
		args: { force: false },
		call: function(req) {
			if (system('command -v ssh-keygen >/dev/null 2>&1') != 0)
				return { error: 'ssh-keygen is not installed (opkg install openssh-keygen / apk add openssh-keygen)' };
			if (stat(KEY) && !req.args.force)
				return { error: 'a key exists already' };
			mkdir('/etc/xguard');
			system('chmod 700 /etc/xguard; rm -f ' + KEY + ' ' + KEY + ".pub; ssh-keygen -q -t ed25519 -N '' -C xguard-router -f " + KEY + ' </dev/null >/dev/null 2>&1');
			return stat(KEY) ? key_info() : { error: 'ssh-keygen failed' };
		}
	},
	// store a private key given by the user (OpenSSH or PEM text, no passphrase)
	ssh_key_import: {
		args: { key: '', force: false },
		call: function(req) {
			let k = trim(replace('' + req.args.key, '\r', '')) + '\n';
			let lines = split(trim(k), '\n');
			let ok = (length(k) <= 16384 && length(lines) >= 3 && match(lines[0], /^-----BEGIN [A-Z ]*PRIVATE KEY-----$/) != null
				&& match(lines[length(lines) - 1], /^-----END [A-Z ]*PRIVATE KEY-----$/) != null);
			for (let i = 1; ok && i < length(lines) - 1; i++)
				if (!match(lines[i], /^[A-Za-z0-9+\/=: ,.-]*$/))
					ok = false;
			if (!ok)
				return { error: 'this does not look like a private key (-----BEGIN ... PRIVATE KEY-----)' };
			if (stat(KEY) && !req.args.force)
				return { error: 'a key exists already' };
			mkdir('/etc/xguard');
			system('chmod 700 /etc/xguard');
			let tmp = '/etc/xguard/.import.key';
			unlink(tmp);
			writefile(tmp, k);
			system('chmod 600 ' + tmp);
			let pub = sh_out("ssh-keygen -y -f '" + tmp + "' </dev/null");
			if (!match(pub, /^ssh-|^ecdsa-|^sk-/)) {
				unlink(tmp);
				return { error: 'the key cannot be used: passphrase-protected or damaged (remove the passphrase first: ssh-keygen -p)' };
			}
			system('mv -f ' + tmp + ' ' + KEY + '; chmod 600 ' + KEY);
			writefile(KEY + '.pub', pub + '\n');
			return key_info();
		}
	},
	logs: {
		call: function() {
			return {
				xguardd: sh_read(RUN + '/xguardd.log', 60),
				xray: sh_read(RUN + '/xray.log', 60),
				ssh: sh_read(RUN + '/ssh.err', 20)
			};
		}
	},
	devices: {
		call: function() {
			let nets = [];
			for (let n in (lsdir('/sys/class/net') || []))
				if (n != 'lo' && !match(n, /^(ifb|ip6|sit|gre|erspan|bonding)/))
					push(nets, n);
			let leases = [];
			for (let line in split(readfile('/tmp/dhcp.leases') || '', '\n')) {
				let f = split(line, ' ');
				if (length(f) >= 4)
					push(leases, { mac: f[1], ip: f[2], name: f[3] });
			}
			return { interfaces: nets, leases: leases };
		}
	}
};

return { xguard: methods };
