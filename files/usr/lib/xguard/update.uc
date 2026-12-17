'use strict';

// Helper of /usr/libexec/xguard/update (the self-update of xguard):
//
//   update.uc cmp <a> <b>                   prints -1, 0 or 1 (a older than, equal to, newer than b)
//   update.uc check <current> <opkg|apk> <repo>   reads the GitHub "latest release" JSON on stdin and prints a JSON
//                                           answer for the web UI: { current, latest, tag, newer, asset, url, sums, notes }
//   update.uc shell <current> <opkg|apk> <repo>   the same input, prints KEY=value lines for the shell script
//
// Only plain https://github.com/<repo>/releases/download/... addresses are accepted from the release data.

import { stdin } from 'fs';

function parts(v) {
	let m = match(replace('' + (v || ''), /^v/, ''), /^[0-9]+(\.[0-9]+)*/);
	let r = [];
	if (m)
		for (let x in split(m[0], '.'))
			push(r, int(x));
	return r;
}

function cmp(a, b) {
	let x = parts(a), y = parts(b);
	let n = length(x) > length(y) ? length(x) : length(y);
	for (let i = 0; i < n; i++) {
		let p = (i < length(x)) ? x[i] : 0, q = (i < length(y)) ? y[i] : 0;
		if (p != q)
			return p < q ? -1 : 1;
	}
	return 0;
}

function release(cur, pm, repo) {
	let j;
	try {
		j = json(stdin.read('all'));
	} catch (e) {
		j = null;
	}
	if (type(j) != 'object' || !j.tag_name)
		return { error: (j && j.message) ? '' + j.message : 'no release data' };
	let tag = '' + j.tag_name;
	// the first part of the notes, cut at a line end (never inside a multi-byte character)
	let notes = substr('' + (j.body || ''), 0, 1800);
	let nl = rindex(notes, '\n');
	if (length('' + (j.body || '')) > 1800 && nl > 0)
		notes = substr(notes, 0, nl);
	let res = { current: cur, tag: tag, latest: replace(tag, /^v/, ''), newer: (cmp(tag, cur) > 0),
		notes: notes, published: j.published_at || '' };
	let base = 'https://github.com/' + repo + '/releases/download/';
	let want = (pm == 'apk') ? /^xguard-[0-9][^\/]*\.apk$/ : /^xguard_[0-9][^\/]*\.ipk$/;
	// The API address of an asset (with "Accept: application/octet-stream") is what the router downloads: the
	// github.com download address answers with a redirect whose headers (several KB) stall OpenWrt's uclient-fetch.
	let api = 'https://api.github.com/repos/' + repo + '/releases/assets/';
	for (let a in (j.assets || [])) {
		let url = '' + (a.browser_download_url || '');
		if (index(url, base) != 0 || !match(url, /^[A-Za-z0-9._~:\/%+-]+$/))
			continue;
		let au = '' + (a.url || '');
		if (index(au, api) != 0 || !match(au, /^[A-Za-z0-9._~:\/%+-]+$/))
			au = '';
		if (match('' + a.name, want)) {
			res.asset = a.name;
			res.url = url;
			res.api = au;
		} else if (a.name == 'SHA256SUMS') {
			res.sums = url;
			res.sums_api = au;
		}
	}
	if (!res.url)
		res.error = 'this release has no package for ' + pm;
	return res;
}

let c = ARGV[0];
if (c == 'cmp') {
	print(cmp(ARGV[1], ARGV[2]), '\n');
} else if (c == 'check' || c == 'shell') {
	let r = release(ARGV[1] || '', ARGV[2] || 'opkg', ARGV[3] || '');
	if (c == 'check')
		print(sprintf('%J', r), '\n');
	else if (r.error)
		print('ERROR=', replace(r.error, /[^A-Za-z0-9 .,:_-]/g, ''), '\n');
	else
		print('TAG=', r.tag, '\nLATEST=', r.latest, '\nNEWER=', r.newer ? 1 : 0, '\nASSET=', r.asset, '\nURL=', r.url, '\nAPI=', r.api || '',
			'\nSUMS=', r.sums || '', '\nSUMS_API=', r.sums_api || '', '\n');
} else {
	warn('usage: update.uc cmp <a> <b> | check|shell <current> <opkg|apk> <repo>\n');
	exit(2);
}
