## xguard @TAG@ — any OpenWrt router (22.03 → 25.12+)

> Verified on a real **Xiaomi AX3000T** (OpenWrt 24.10, aarch64) and in OpenWrt 22.03 / 23.05 / 24.10 / 25.12 rootfs images (packages install with their dependencies; all test suites pass). Keep a backup of your settings. / روی **Xiaomi AX3000T** واقعی (OpenWrt 24.10) و در ایمیج‌های OpenWrt 22.03 / 23.05 / 24.10 / 25.12 آزموده شده. از تنظیمات پشتیبان بگیرید.

### What to download / چه چیزی بگیرم
The package is **small (~130 KB) and the same for every CPU**. Only xray is per CPU (10–13 MB) and it is a **separate file** — on a router with little flash it is kept in RAM (`/tmp`), not on flash. / بسته **کم‌حجم (حدود ۱۳۰ کیلوبایت) و برای همهٔ CPUها یکی** است. فقط xray مخصوص هر CPU است (۱۰ تا ۱۳ مگابایت) و **فایل جداست** — روی روتر با فلش کم در RAM (`/tmp`) نگه داشته می‌شود، نه روی فلش.

| OpenWrt | Package manager | Package file |
|---|---|---|
| 22.03, 23.05, 24.10 | opkg | `xguard_@IPKVER@-1_all.ipk` |
| 25.12 and later / به بعد | apk | `xguard-@APKVER@-r1.apk` (`apk add --allow-untrusted`) |
| 21.02 and older / قدیمی‌تر | — | not supported (no ucode / firewall4) / پشتیبانی نمی‌شود |

**xray for your CPU** (only needed for offline installs or your own mirror — the installer downloads it by itself) / **xray مخصوص CPU شما** (فقط برای نصب آفلاین یا mirror؛ نصب‌کننده خودش دانلود می‌کند). On the router / روی روتر: `grep DISTRIB_ARCH /etc/openwrt_release`

| `DISTRIB_ARCH` begins with | File | Example routers / نمونه |
|---|---|---|
| `aarch64_` | `xray-arm64-v8a.gz` | Xiaomi AX3000T, AX3600, Redmi AX6000, GL.iNet MT3000/MT6000, Raspberry Pi 3/4/5 |
| `mipsel_` | `xray-mips32le.gz` | Xiaomi 4A Gigabit, 4C, Redmi AC2100, Netgear R6220 (MT7621 / MT76x8) |
| `mips_` | `xray-mips32.gz` | TP-Link Archer C7, GL.iNet AR750 (ath79 / QCA) |
| `arm_cortex-a` | `xray-arm32-v7a.gz` | IPQ40xx (GL.iNet B1300, Fritz!Box 4040), Linksys WRT (mvebu), Raspberry Pi 2 |
| `arm_arm1176` / `arm_mpcore` | `xray-arm32-v6.gz` | Raspberry Pi 1 / Zero |
| other `arm_` | `xray-arm32-v5.gz` | Kirkwood, older NAS boxes |
| `x86_64` / `i386_` | `xray-64.gz` / `xray-32.gz` | PC / VM |
| `mips64_` / `mips64el_` | `xray-mips64.gz` / `xray-mips64le.gz` | Octeon / Loongson |
| `riscv64_` / `loongarch64_` | `xray-riscv64.gz` / `xray-loong64.gz` | RISC-V / LoongArch |

Each `xray-<arch>.gz` has a `.sha256` next to it. / کنار هر `xray-<arch>.gz` یک فایل `.sha256` هست.

### Install / نصب
**Router can reach GitHub / روتر به GitHub دسترسی دارد:**
```sh
wget -O /tmp/install.sh https://github.com/OWNER/REPO/releases/download/@TAG@/install.sh
sh /tmp/install.sh            # --storage ram|flash|system   --keep-dnsmasq   --with-ssh
```
**GitHub blocked on the router / GitHub روی روتر بسته است:** on a PC download `install.sh`, the package for your OpenWrt and `xray-<arch>.gz` + `.sha256` for your CPU; copy all four into one directory on the router (`scp -O`) and run `sh install.sh` there. The router still needs its OpenWrt feeds (downloads.openwrt.org) for the dependencies. / روی PC فایل `install.sh`، بستهٔ نسخهٔ OpenWrt خود و `xray-<arch>.gz` با `.sha256` را بگیرید، هر چهار فایل را در یک پوشه روی روتر کپی کنید و همان‌جا `sh install.sh` را اجرا کنید. روتر برای وابستگی‌ها همچنان به مخزن OpenWrt نیاز دارد.

**Small flash (e.g. Xiaomi 4A Gigabit, 16 MB) / فلش کم:** `sh install.sh --keep-dnsmasq` (keeps the stock dnsmasq, saves ~1.5 MB). xguard needs about 1.5 MB of flash (the SSH client, 5 MB, is **not** installed unless you pass `--with-ssh`). / حدود ۱٫۵ مگابایت فلش لازم است (کلاینت SSH با ۵ مگابایت فقط با `--with-ssh` نصب می‌شود).

Then open `http://<router>/xguard/`. / بعد `http://<router>/xguard/` را باز کنید.

### Other files / فایل‌های دیگر
`SHA256SUMS` — checksums of every file / چک‌سام همهٔ فایل‌ها.

Full guide / راهنمای کامل: [docs/INSTALL.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.md) · [docs/INSTALL.fa.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.fa.md)

xray-core (MPL-2.0) is the unmodified official binary — see `NOTICE.md`.
