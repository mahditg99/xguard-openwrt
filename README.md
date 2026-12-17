# xguard

**Whole-router VPN with a fail-closed kill-switch for OpenWrt, powered by xray-core — one package for any router.**

🇮🇷 [فارسی](README.fa.md) · 🇬🇧 English

xguard is a lightweight alternative to passwall. It turns an OpenWrt router into a VPN gateway: choose which Wi‑Fi networks / LAN ports / devices go through the tunnel and which don't, and if the tunnel drops, those clients get **no internet at all** instead of silently falling back to your ISP connection.

It is a **package** for an existing OpenWrt installation (22.03 or newer, any model, any CPU), not a firmware: installing it pulls in its dependencies from your router's own package feeds and downloads the right xray-core build for the router's CPU.

> **Status: 3.0.** Verified on real hardware: **Xiaomi AX3000T** (OpenWrt 24.10, aarch64, 256 MB) — installed with `install.sh` (dependencies and xray from the feeds), tunnel, xray in RAM / on flash / system binary, per-user blocking and the kill-switch with live clients; **Xiaomi 4A Gigabit** (24.10, mipsel, 128 MB) with 1.x. The packages install on OpenWrt 22.03, 23.05, 24.10 and 25.12 (tested in OpenWrt's rootfs images), where all automated test suites pass as well. Please report results from other models.

## Features

- **Any OpenWrt router, 22.03 → 25.12+**: `.ipk` for opkg (22.03–24.10), `.apk` for apk (25.12+), and an `install.sh` that picks the right one, installs dependencies, swaps in `dnsmasq-full` and fetches xray.
- **xray where you want it**: in **RAM** (nothing on flash), on **flash** (survives reboots, frees ~30 MB of RAM) or an existing **system** binary. Switchable at any time; falls back to RAM when flash is full.
- **xray downloaded for your CPU**: from GitHub, or from the router's package feed where GitHub is blocked, or your own mirror (`xray-{arch}.gz`), or pushed from a PC.
- **VPN per interface or device**: each interface (Wi‑Fi, LAN port…) or device (MAC/IP) is `vpn`, `direct` or `block`; global default *everything direct* or *everything VPN*.
- **Real kill-switch (fail-closed)**: nftables rules are loaded *before* the network comes up and stay in place across xray restarts, node switches and crashes. WAN interfaces are detected from the firewall (WAN port, PPPoE, Wi‑Fi client uplink, …).
- **Per-user site blocking**: block sites/apps/addresses for one device only — everybody else is unaffected — plus a global blacklist. Enforced in the firewall (DNS-learned addresses) and, for VPN traffic, by xray's SNI check.
- **Updates from the web UI:** shows the installed version, checks GitHub for a newer release and installs it (or installs an uploaded `.ipk`/`.apk` when GitHub is blocked).
- **Everything xray supports**: `vless://`, `vmess://`, `trojan://`, `ss://`, `socks://` links (TCP, WS, gRPC, HTTPUpgrade, XHTTP, mKCP, TLS, Reality, Vision) **plus raw xray outbound JSON** (WireGuard, Hysteria, `dialerProxy` chains, …); a form editor for fragment, fingerprint, mux, …
- **SSH tunnel** as an outbound (`ssh -D` → xray socks outbound).
- **Retries forever**: endless restarts with capped backoff, failover to the next node, endless download retries.
- **Per-user speed limits**, **usage report per client and site**, **daily quotas** with two allowances (whitelist / VPN) that survive reboots.
- **No DNS leaks**: dnsmasq resolves only through the tunnel.
- **Small-router friendly**: memory limits sized from the router's RAM, zram on 128 MB boards, RSS watchdog, no geoip/geosite files.
- **Web UI** in Persian and English (right-to-left / left-to-right, light and dark theme) at `http://<router>/xguard/` (also under LuCI *Services*), and a CLI (`xguardctl`).

## Quick start

On the router (OpenWrt 22.03+, online), as root:

```sh
wget -O /tmp/install.sh https://raw.githubusercontent.com/mahditg99/xguard-openwrt/main/tools/install.sh
sh /tmp/install.sh                    # options: --storage ram|flash|system  --no-xray  --keep-dnsmasq
```
If GitHub is blocked on your router's network, download `install.sh`, the package for your OpenWrt (~130 KB, the same for every CPU) and `xray-<arch>.gz` + `.sha256` for your CPU (`xray-arm64-v8a` for the AX3000T, `xray-mips32le` for MT7621 routers like the 4A Gigabit; 10–13 MB) from the [latest release](../../releases/latest) on a PC, copy them into one directory on the router (`scp -O`) and run `sh install.sh` there. On a small-flash router add `--keep-dnsmasq`.

Then open `http://<router>/xguard/` → **Nodes**: paste a link → **Network**: choose what uses the VPN → switch **Enable** on.

Details: **[docs/INSTALL.md](docs/INSTALL.md)** · [Configuration](docs/CONFIGURATION.md) · [Troubleshooting](docs/TROUBLESHOOTING.md) · [Building & releases](docs/BUILD.md)

## How it works

```
 clients ─► nftables (own table, runs before fw4) ─► xray-core (RAM, flash or system binary)
              │ per-user blocks, kill-switch,           ├─ vless / vmess / trojan / ss / wireguard …
              │ speed limits, quotas                    └─ socks ◄─ ssh -D   (SSH tunnel)
              │ REDIRECT (tcp) / TPROXY (udp)
              ▼
        xguardd supervisor (ash): health checks, failover, memory watchdog, clock fix,
                                  endless retries, xray download for the router's CPU
```

- `files/` is the package payload (init script, supervisor, ucode generators, rpcd API, web UI). It is architecture independent; only xray-core is per CPU.
- Dependencies (installed by opkg/apk, about 1.6 MB installed): `ucode` + modules, `rpcd-mod-ucode`, `uhttpd-mod-ubus`, `firewall4`, `kmod-nft-tproxy`, `ip-full`, `zram-swap`, `unzip` the SSH client (`openssh-client`, `openssh-keygen`, `sshpass`; ~2 MB, needed by SSH-tunnel nodes) and — via the installer, optional — `dnsmasq-full` (+1.4 MB).
- xray-core is the unmodified official binary (or the one from your package feed), verified by SHA-256 / the feed signature.

## Limits you should know

- **OpenWrt 22.03 or newer.** 21.02 and older lack `ucode` and `firewall4`.
- **IPv4 only.** IPv6 from VPN/blocked clients is dropped by the kill-switch, not tunnelled.
- The router's **own** traffic (opkg, NTP, …) is not proxied unless you set `router_mode 'vpn'` (Network tab).
- DNS for **all** clients (even `direct` ones) goes through the tunnel; if xray is down, DNS is down (on purpose, to avoid leaks).
- Domain blocks/exemptions rely on the router's DNS; a client using its own DNS (DoH) can bypass them on the direct path.
- Speed limits are **policing** (excess packets are dropped), not smooth shaping.
- SSH nodes carry TCP only (no UDP; QUIC is blocked so browsers fall back to TCP).
- `hysteria2://`-style share links are not parsed yet — use a raw JSON node.
- Do not run it together with passwall/OpenClash/homeproxy enabled.

## Testing

```
tests/test-features.sh    per-user blocks, xray storage, CPU detection, WAN detection, memory sizing: 47 checks
tests/test-acct.sh        accounting, quotas, reports: 56 checks
tests/sim-supervisor.sh   real xguardd + generators in a sandbox (stubbed nft/ip/uci, fake xray): 42 checks
CI                        all of the above on OpenWrt 22.03, 23.05, 24.10, 25.12 (rootfs containers) + syntax + package build
manual (done, AX3000T)    install.sh with real feeds; tunnel; storage switching; per-user blocking and kill-switch with
                          network-namespace clients; download while the tunnel is down
```

## Security notes

- Set a root password. The web UI and SSH both use it.
- The web UI is plain HTTP on the router's interfaces (fw4's default policy rejects it from the WAN side). Do not expose it to untrusted networks.
- SSH-node passwords are stored in `/etc/config/xguard` (mode 600). Prefer keys (`xguardctl genkey`).
- The `.apk` is not signed by OpenWrt (`--allow-untrusted`); verify it against `SHA256SUMS`.
- Never publish router backups (`sysupgrade -b`): they contain Wi‑Fi keys.

## License

MIT for xguard's own code (see [LICENSE](LICENSE)). The release's `xray-<arch>.gz` files are the unmodified Xray-core binary under its own license — see [NOTICE.md](NOTICE.md). Not affiliated with OpenWrt, XTLS/Xray, Xiaomi or passwall.
