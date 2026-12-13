# Third-party software / نرم‌افزارهای ثالث

xguard's own code (everything under `files/`, `tools/`, `tests/`, `docs/`) is MIT licensed (see `LICENSE`), except the bundled font listed below.

xguard is distributed as a package; it does not bundle OpenWrt. It uses, installs or downloads software under its own licenses:

| Component | License | Where it comes from |
|---|---|---|
| OpenWrt packages xguard depends on (ucode, rpcd, uhttpd, nftables, dnsmasq-full, OpenSSH client, OpenSSL, sshpass, unzip, …) | GPL-2.0 and others (per package) | Installed by opkg/apk from the router's own OpenWrt package feeds, unmodified |
| [Vazirmatn](https://github.com/rastikerdar/vazirmatn) font (`files/www/xguard/vazirmatn.woff2`) | SIL Open Font License 1.1 | Bundled with the web UI: a subset (Persian + basic Latin, all weights) of the variable font v33.003, unmodified otherwise; copyright and license are kept in the font's name table. Copyright 2015 The Vazirmatn Project Authors |
| [Xray-core](https://github.com/XTLS/Xray-core) | MPL-2.0 | Downloaded by the router: the **unmodified official binary** from the Xray-core release, or the `xray-core` package of the router's feed. The release's `xray-<arch>.gz` files are the official binaries repacked as gzip. Source: <https://github.com/XTLS/Xray-core> |

OpenWrt sources are available from <https://downloads.openwrt.org/> and <https://git.openwrt.org/>.

xguard is an independent project and is not affiliated with OpenWrt, Xray-core/XTLS, Xiaomi or the passwall project.
