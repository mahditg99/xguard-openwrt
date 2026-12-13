#!/bin/sh
# Forced command for the router's mirror key: it can ONLY read the xray files in /srv/xguard
# (xray-<arch>.gz, xray-<arch>.gz.sha256, and the older single-model xray.gz / xray.gz.sha256).
# The router asks for "cat <path>/<file>"; <path> is ignored, only the file name counts.
case "$SSH_ORIGINAL_COMMAND" in
	"cat "*) f=${SSH_ORIGINAL_COMMAND##*/} ;;
	*) echo "denied" >&2; exit 1 ;;
esac
case "$f" in
	*[!A-Za-z0-9._-]*) echo "denied" >&2; exit 1 ;;
	xray.gz|xray.gz.sha256|xray-*.gz|xray-*.gz.sha256) exec cat "/srv/xguard/$f" ;;
	*) echo "denied" >&2; exit 1 ;;
esac
