# (appended to the package's pre-remove script, after default_prerm; shared by ipk and apk)
# a real removal (not an upgrade) must also drop the kill-switch, the DNS hook and the routing rule
if [ -z "${IPKG_INSTROOT}" ] && [ "${PKG_UPGRADE}" != "1" ]; then
	/usr/sbin/xguardd unguard >/dev/null 2>&1
	for p in $(pgrep -f 'run -c /tmp/xguard/config.json'); do kill $p 2>/dev/null; done
	# the binary xguard downloaded (RAM or flash); a system one (xray-core package) is left alone
	rm -f /tmp/xguard/xray /usr/share/xguard/xray /usr/share/xguard/xray.part /usr/share/xguard/xray.new
	rmdir /usr/share/xguard 2>/dev/null
fi
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
