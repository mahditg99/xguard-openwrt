# Package metadata shared by build-ipk.sh (opkg) and build-apk.sh (apk). Sourced, not run.
#
# Dependencies are installed by the package manager from the router's own feeds. They exist under these names in
# OpenWrt 22.03, 23.05, 24.10 and 25.12. Not listed on purpose:
#   dnsmasq-full  conflicts with the preinstalled dnsmasq, so a plain dependency would make the install fail;
#                 install.sh swaps it (xguard also works with plain dnsmasq, see docs/INSTALL.md)
#   xray-core     the feed versions are old; xguard downloads the official build for the router's CPU itself
# openssh-client, openssh-keygen and sshpass ARE dependencies: SSH-tunnel nodes (ssh -D, which dropbear's dbclient
# cannot do), password logins and ssh:// xray sources need them. About 2 MB packed / 1-5 MB installed (less when
# libopenssl is already there, as it is on most routers with HTTPS or wget-ssl).

XG_DEPENDS="libc ucode ucode-mod-fs ucode-mod-uci ucode-mod-ubus rpcd rpcd-mod-ucode uhttpd uhttpd-mod-ubus ip-full firewall4 kmod-nft-tproxy uclient-fetch ca-bundle kmod-zram zram-swap unzip openssh-client openssh-keygen sshpass"
XG_SUMMARY="Whole-router VPN with a fail-closed kill-switch (xray-core)"
XG_DESCRIPTION="Web UI at /xguard/, CLI xguardctl. Per-interface/per-device VPN, kill-switch, per-user site blocking, speed limits, daily quotas, usage report. xray-core is downloaded for the router's CPU (RAM, flash or an existing binary)."
