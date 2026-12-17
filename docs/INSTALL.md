# Installation guide

🇮🇷 [فارسی](INSTALL.fa.md) · 🇬🇧 English · [← README](../README.md)

xguard is a **package** that you install on a router that already runs OpenWrt. It does not replace your firmware: your network, Wi‑Fi and other packages stay as they are. The package manager installs everything xguard needs from your router's own package feeds.

## 0. Requirements

| | |
|---|---|
| OpenWrt | **22.03, 23.05, 24.10 or 25.12** (and later). 22.03–24.10 use `opkg` → `.ipk`; 25.12+ uses `apk` → `.apk`. OpenWrt 21.02 and older are not supported: they have no `ucode` and no `firewall4`, which xguard is built on. |
| Router | Any model OpenWrt supports, any CPU (MIPS, ARM, AArch64, x86, RISC-V). xray-core is downloaded for the router's CPU automatically. Tested: **Xiaomi AX3000T** (MediaTek Filogic, aarch64, 256 MB), **Xiaomi 4A Gigabit** (MT7621, mipsel, 128 MB). |
| RAM | 128 MB minimum. With 128 MB keep xray on flash if you can (see step 4), or in RAM with zram. |
| Flash | xguard itself and the dependencies it needs on a typical router add up to about **1.6 MB** installed (≈ 0.6 MB to download; numbers for mipsel OpenWrt 24.10 — `ip-full`, `ucode` modules, `rpcd`, `uhttpd` modules, `kmod-nft-tproxy`, `unzip`, `zram-swap`). `dnsmasq-full` replaces `dnsmasq` and adds about **1.4 MB** (skip it with `--keep-dnsmasq`). The SSH client (`openssh-client`, `openssh-keygen`, `sshpass`: about **2 MB** to download, **1–5 MB** installed — less when OpenSSL is already on the router) is installed with xguard: SSH-tunnel nodes and `ssh://` xray sources need it. xray is **not** on flash by default (RAM). Keeping it on flash needs another **~25–35 MB**. Check `df -h /overlay`. |
| Internet | The router must reach its package feeds (`opkg update` / `apk update` must work) and have a correct clock. |
| A VPN node | A `vless://` / `vmess://` / `trojan://` / `ss://` / `socks://` link, a raw xray outbound JSON, or an SSH server. |

Before you start, keep a backup of your settings:
```sh
ssh root@<router> 'sysupgrade -b /tmp/backup.tar.gz && cat /tmp/backup.tar.gz' > router-backup.tar.gz
```
(It contains your Wi‑Fi passwords — keep it private.)

## 1. Install

### a) With the installer (recommended)

On the router (SSH in as root), with internet access:

```sh
wget -O /tmp/install.sh https://raw.githubusercontent.com/mahditg99/xguard-openwrt/main/tools/install.sh
sh /tmp/install.sh
```
(`raw.githubusercontent.com` is used on purpose: `github.com/.../releases/download/...` answers with very long headers that OpenWrt's `wget`/`uclient-fetch` cannot read, so a download from there stalls on many routers. The installer fetches the package through GitHub's API for the same reason.)

**GitHub blocked on the router** (common in Iran): on a PC download from the [latest release](../../../releases/latest) `install.sh`, the package for your OpenWrt (`xguard_*.ipk` for 22.03–24.10, `xguard-*.apk` for 25.12+, about 130 KB) and **xray for your CPU** — `xray-<arch>.gz` plus its `.sha256` (10–13 MB; `grep DISTRIB_ARCH /etc/openwrt_release` on the router tells which one: `aarch64_…` → `arm64-v8a`, `mipsel_…` → `mips32le`, `mips_…` → `mips32`, `arm_cortex-a…` → `arm32-v7a`, `x86_64` → `64`; full table in the release notes). Copy all of them into one directory on the router and run the installer there:
```sh
scp -O install.sh xguard_*.ipk xray-mips32le.gz xray-mips32le.gz.sha256 root@<router>:/tmp/xg/
ssh root@<router> 'cd /tmp/xg && sh install.sh'
```
The installer then uses the local package and the local xray (the package is the same for every CPU; only xray differs); the router only needs its OpenWrt package feeds for the dependencies. Keep the xray file out of the flash if space is tight: copy to `/tmp` (RAM), which is where it lives with the default `ram` storage anyway.

The installer:
1. checks the OpenWrt version and picks `opkg` or `apk`;
2. updates the package lists;
3. replaces `dnsmasq` by **`dnsmasq-full`** (your `/etc/config/dhcp` is kept exactly as it was; everything is downloaded before the old one is removed);
4. installs xguard **and all its dependencies** (`ucode` modules, `rpcd-mod-ucode`, `uhttpd-mod-ubus`, `kmod-nft-tproxy`, `ip-full`, `zram-swap`, `unzip`, the SSH client (`openssh-client`, `openssh-keygen`, `sshpass`), …);
5. downloads xray-core for this router's CPU (from GitHub, or from the router's package feed if GitHub is blocked);
6. prints the address of the web UI.

Nothing is enabled yet: no traffic is touched until you switch xguard on.

Options (`sh install.sh --help`):

| Option | |
|---|---|
| `--storage ram\|flash\|system` | where xray lives (step 4); default `ram` |
| `--no-xray` | do not download xray now (it is downloaded when you enable xguard) |
| `--keep-dnsmasq` | keep the plain `dnsmasq` (see below); saves ~1.4 MB of flash |
| `--with-ssh` | no longer needed (accepted, ignored): the SSH client is always installed |

With `wget … | sh -s -- --storage flash` options also work when piping.

### b) By hand

```sh
# OpenWrt 22.03 / 23.05 / 24.10
opkg update
opkg remove dnsmasq && opkg install dnsmasq-full     # optional but recommended, see below
opkg install /tmp/xguard_*_all.ipk

# OpenWrt 25.12+
apk update
apk add dnsmasq-full                                 # replaces dnsmasq in one step
apk add --allow-untrusted /tmp/xguard-*.apk          # the package is not signed by OpenWrt
```
(`opkg remove dnsmasq` stops DNS/DHCP for a moment; with opkg download `dnsmasq-full` first if your connection is flaky.)

**Why dnsmasq-full?** Only it can put the addresses of exempted / per-user blocked *domains* into nftables sets at the moment it resolves them. With plain `dnsmasq` xguard still works: those addresses are then added from the DNS log a few seconds later, so the first connection to an exempted domain may still go through the tunnel, and a per-user domain block takes a few seconds to apply to *direct* traffic (VPN traffic is checked by xray immediately).

## 2. Configure (web UI)

Open **`http://<router>/xguard/`** and log in as `root`. If LuCI is installed the same page is also under **Services → xguard VPN**.

1. **Nodes** → *Add node*: paste a link (use *Check link*), or choose *Raw xray JSON* / *SSH tunnel*. Mark one node as *main*; the others are failover (in list order).
2. **Network** → choose the default policy (*everything direct* or *everything VPN*) and set interfaces / devices to **VPN**, **Direct** or **Block**. Device names are the kernel's (`phy0-ap0` = first Wi‑Fi AP, `lan1`, `lan2`, … on DSA switches, `wlan0`, `eth0.1` on older targets).
3. *(Optional)* **Blocking** (for everybody, or per user), **Limits and quotas**, **Settings**.
4. Switch **Enabled** (top right). From now on the kill-switch protects every VPN/Block client.

The WAN (internet-facing) interfaces are detected from your firewall: the networks of the masquerading zone — the WAN port, PPPoE, a Wi‑Fi client uplink (`wwan`), USB tethering… `xguardctl wan` shows them; *Settings → WAN interfaces* overrides the detection.

Command-line equivalent: see [CONFIGURATION.md](CONFIGURATION.md).

## 3. Verify

```sh
xguardctl status        # status=running, alive=1, delay=…, xray_where=ram|flash|system
```
- From a client that goes through the VPN: the public IP must be the VPN's (`curl https://ifconfig.me`).
- **Test the kill-switch:** on the router `touch /tmp/xguard/hold; xguardctl restart`. VPN clients must lose internet completely (`status` becomes `updating`). `rm /tmp/xguard/hold` and it recovers by itself.
- Watch memory: `xguardctl status` (`rss_kb`, `avail_kb`) and `free -m`.

## 4. Where xray lives (RAM, flash or system)

xray-core is a 25–35 MB program. You choose where it is kept (web UI → *Settings → Where xray lives*, or `uci set xguard.main.xray_storage=…`):

| `xray_storage` | Path | Pros | Cons |
|---|---|---|---|
| `ram` *(default)* | `/tmp/xguard/xray` | nothing is written to flash; works with tiny flash | uses ~30–35 MB of RAM all the time; downloaded again after every reboot |
| `flash` | `/usr/share/xguard/xray` | survives reboots (no download at boot); frees that RAM (the kernel reads the program from flash as needed) | needs ~25–35 MB of free flash |
| `system` | `xray_path`, default `/usr/bin/xray` | uses an xray you installed yourself (e.g. the `xray-core` package) | xguard never updates it; feed versions can be old and may not work with your server |

Switching moves the binary you already have to the new place (if there is room) and restarts xray once. If flash turns out to be too full, xguard keeps xray in RAM and says so in the status (`xray_where=ram`). Removing the package deletes the binary xguard downloaded (never a `system` one).

## 5. Getting xray onto the router

The router downloads xray itself — when you install, when you enable xguard with no binary present, after a reboot with `ram` storage, and on `xguardctl update-xray`. It tries the sources in order (`list source`, web UI → *Settings*), forever, with backoff:

| Source | |
|---|---|
| `github` | the latest official Xray-core release for this CPU (`github:v26.1.1` = that version); verified against the project's `.dgst` |
| `feed` | the `xray-core` package of the router's package feeds (only its binary is used, the package is not installed). Works where GitHub is blocked; the version can be older (22.03: 1.8.x). |
| `https://host/path/xray-{arch}.gz` | your own mirror; `{arch}` becomes this router's build name (`xguardctl arch`: `arm64-v8a`, `mips32le`, `arm32-v7a`, …). `<url>.sha256` must hold the sha256 of the **uncompressed** binary. Files for every CPU: `tools/build-xray.sh`. |
| `ssh://user@host[:port]/path/xray-{arch}.gz` | your own server over SSH (key `/etc/xguard/id_ed25519`, `xguardctl genkey`); a locked-down helper is in [`tools/mirror/`](../tools/mirror) |

Default: `github`, then `feed`. While xguard is enabled the router's DNS goes through the tunnel, which is down during the download; xguard therefore resolves just the download domains through your ISP's resolvers for the duration of the download.

**Push it from your PC** when the router cannot download anything:
```powershell
powershell -File tools\push-xray.ps1 -Router <router>      # Windows: asks the router for its CPU, downloads, pushes
```
```sh
cat xray-<arch>.gz | ssh root@<router> "xguardctl push-xray $(cut -d' ' -f1 xray-<arch>.gz.sha256)"
```
The release contains `xray-<arch>.gz` files for the common CPUs.

`xguardctl fetch-xray` downloads now (also while xguard is disabled).

## 6. Updating

- **xguard, from the web UI** (3.0.2 and later): *Settings → Version & update*. *Check for updates* asks GitHub for the latest release; *Update from GitHub* downloads it, verifies it against `SHA256SUMS` and installs it. When GitHub is blocked on the router, download `xguard_*.ipk` (OpenWrt 22.03–24.10) or `xguard-*.apk` (25.12+) on a PC and use *Update from a file*. Your settings are kept; you sign in again afterwards. The installed version is also shown in the page header (`cat /etc/xguard.version` on the router). The repository can be changed with `option update_repo 'owner/name'`.
- **xguard, from the shell:** run the new `install.sh` again (or `opkg install` / `apk add --allow-untrusted` the new package). `/etc/config/xguard` is kept.
- **xray-core:** `xguardctl update-xray` (or the button in *Status*), or push a new one.
- **OpenWrt sysupgrade:** packages you added are not kept by a sysupgrade. Afterwards install xguard again (your settings come back if you kept `/etc/config/xguard`).

## 7. Emergency off / uninstall

```sh
xguardctl disable                 # kill-switch and DNS hook removed within ~5 s
/usr/sbin/xguardd unguard         # the same, immediately, even if the supervisor is dead
opkg remove xguard                # or: apk del xguard   (also removes the kill-switch, DNS hook and routing rule)
```
The dependencies stay installed; remove them by hand if you want (`dnsmasq-full` → `dnsmasq` only if you know you do not need it).

## 8. Other transparent proxies

Do not run xguard together with passwall, passwall2, OpenClash or homeproxy: they all take over DNS and the firewall. Disable the other one first (the installer warns if one is enabled). Having them installed but disabled is fine.
