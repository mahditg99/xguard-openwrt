## xguard @TAG@ — any OpenWrt router (22.03 → 25.12+)

> Verified on a real **Xiaomi AX3000T** (OpenWrt 24.10, aarch64) and in OpenWrt 22.03 / 23.05 / 24.10 / 25.12 rootfs images (packages install with their dependencies; all test suites pass). Keep a backup of your settings. / روی **Xiaomi AX3000T** واقعی (OpenWrt 24.10) و در ایمیج‌های OpenWrt 22.03 / 23.05 / 24.10 / 25.12 آزموده شده. از تنظیمات پشتیبان بگیرید.

### Install / نصب
On the router, as root / روی روتر با کاربر root:
```sh
wget -O /tmp/install.sh https://github.com/OWNER/REPO/releases/download/@TAG@/install.sh
sh /tmp/install.sh            # --storage ram|flash|system   --no-xray   --keep-dnsmasq
```
GitHub blocked? Download `install.sh` + the package below on a PC, copy both into one directory on the router, run `sh install.sh` there. / اگر GitHub بسته است: `install.sh` و بستهٔ زیر را روی PC بگیرید، در یک پوشه روی روتر کپی کنید و همان‌جا `sh install.sh` را اجرا کنید.

Then open `http://<router>/xguard/`. / بعد `http://<router>/xguard/` را باز کنید.

### Files / فایل‌ها
| File | What it is / چیست |
|---|---|
| `install.sh` | Installer: picks the package, installs dependencies, swaps in dnsmasq-full, downloads xray for the router's CPU / نصب‌کننده |
| `xguard_@IPKVER@-1_all.ipk` | Package for OpenWrt 22.03 / 23.05 / 24.10 (opkg) / بسته برای opkg |
| `xguard-@APKVER@-r1.apk` | Package for OpenWrt 25.12+ (apk; `apk add --allow-untrusted`) / بسته برای apk |
| `xray-<arch>.gz` + `.sha256` | Xray-core @XRAY@ (official binaries, gzip) for mirrors / `push-xray` — the router normally downloads xray itself / برای mirror یا ارسال دستی؛ روتر معمولاً خودش دانلود می‌کند |
| `SHA256SUMS` | Checksums / چک‌سام‌ها |

`xguardctl arch` on the router tells which `xray-<arch>.gz` it needs. / دستور `xguardctl arch` روی روتر می‌گوید کدام فایل را لازم دارد.

Full guide / راهنمای کامل: [docs/INSTALL.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.md) · [docs/INSTALL.fa.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.fa.md)

xray-core (MPL-2.0) is the unmodified official binary — see `NOTICE.md`.
