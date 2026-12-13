# (appended to the package's post-install script, after default_postinst; shared by ipk and apk)
# older versions stopped at K99, which runs after the file systems are unmounted: drop that stale link
rm -f "${IPKG_INSTROOT}/etc/rc.d/K99xguard"
if [ -z "${IPKG_INSTROOT}" ]; then
	# rpcd loads its ucode plugins (our API) and ACL files at start
	/etc/init.d/rpcd restart >/dev/null 2>&1
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache    # LuCI rebuilds its menu (Services -> xguard VPN)
fi
