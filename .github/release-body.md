## xguard @TAG@ — any OpenWrt router (22.03 → 25.12+)

> Verified on a real **Xiaomi AX3000T** (OpenWrt 24.10, aarch64) and in OpenWrt 22.03 / 23.05 / 24.10 / 25.12 rootfs images (packages install with their dependencies; all test suites pass). Keep a backup of your settings. / روی **Xiaomi AX3000T** واقعی (OpenWrt 24.10) و در ایمیج‌های OpenWrt 22.03 / 23.05 / 24.10 / 25.12 آزموده شده. از تنظیمات پشتیبان بگیرید.

### 1. Which CPU does my router have? / CPU روتر من چیست؟
On the router / روی روتر: `grep DISTRIB_ARCH /etc/openwrt_release`

| `DISTRIB_ARCH` begins with | Bundle / بسته | Example routers / نمونه |
|---|---|---|
| `aarch64_` | `xguard-@TAG@-arm64-v8a.tar.gz` | Xiaomi AX3000T, AX3600, Redmi AX6000, GL.iNet MT3000/MT6000, Raspberry Pi 3/4/5 (64-bit), Filogic / IPQ807x |
| `mipsel_` | `xguard-@TAG@-mips32le.tar.gz` | Xiaomi 4A Gigabit, 4C, Redmi AC2100, Netgear R6220 (MT7621 / MT76x8) |
| `mips_` | `xguard-@TAG@-mips32.tar.gz` | TP-Link Archer C7, GL.iNet AR750 (ath79 / QCA) |
| `arm_cortex-a` | `xguard-@TAG@-arm32-v7a.tar.gz` | IPQ40xx (GL.iNet B1300, Fritz!Box 4040), Linksys WRT (mvebu), Raspberry Pi 2 |
| `arm_arm1176` / `arm_mpcore` | `xguard-@TAG@-arm32-v6.tar.gz` | Raspberry Pi 1 / Zero, Cavium |
| other `arm_` | `xguard-@TAG@-arm32-v5.tar.gz` | Kirkwood, older NAS boxes |
| `x86_64` | `xguard-@TAG@-64.tar.gz` | PC / VM / x86 routers |
| `i386_` | `xguard-@TAG@-32.tar.gz` | old 32-bit PCs |
| `mips64_` / `mips64el_` | `xguard-@TAG@-mips64.tar.gz` / `…-mips64le.tar.gz` | Octeon (EdgeRouter) / Loongson |
| `riscv64_` / `loongarch64_` | `xguard-@TAG@-riscv64.tar.gz` / `…-loong64.tar.gz` | RISC-V / LoongArch boards |

Each bundle holds both packages, `install.sh` and the xray-core @XRAY@ build for that CPU. / هر بسته هر دو بستهٔ نصبی، `install.sh` و xray-core @XRAY@ مخصوص همان CPU را دارد.

### 2. Install / نصب
**Router can reach GitHub / روتر به GitHub دسترسی دارد:**
```sh
wget -O /tmp/install.sh https://github.com/OWNER/REPO/releases/download/@TAG@/install.sh
sh /tmp/install.sh            # --storage ram|flash|system   --keep-dnsmasq
```
**GitHub blocked on the router (e.g. in Iran) / GitHub روی روتر بسته است:** download your CPU's bundle on a PC, then / بستهٔ CPU خود را روی PC بگیرید، بعد:
```sh
scp -O xguard-@TAG@-<arch>.tar.gz root@<router>:/tmp/
ssh root@<router> 'cd /tmp && tar xzf xguard-@TAG@-<arch>.tar.gz && cd xguard-@TAG@-<arch> && sh install.sh'
```
The router still needs its OpenWrt package feeds (downloads.openwrt.org) for the dependencies. / روتر برای وابستگی‌ها همچنان به مخزن بسته‌های OpenWrt نیاز دارد.

Then open `http://<router>/xguard/`. / بعد `http://<router>/xguard/` را باز کنید.

### 3. Which package for which OpenWrt? / کدام بسته برای کدام نسخه؟
`install.sh` picks it automatically. / `install.sh` خودش انتخاب می‌کند.

| OpenWrt | Package manager | File |
|---|---|---|
| 22.03, 23.05, 24.10 | opkg | `xguard_@IPKVER@-1_all.ipk` |
| 25.12 and later / به بعد | apk | `xguard-@APKVER@-r1.apk` (`apk add --allow-untrusted`) |
| 21.02 and older / قدیمی‌تر | — | not supported (no ucode / firewall4) / پشتیبانی نمی‌شود |

The package itself is the same for every CPU; only xray differs. / خود بسته برای همهٔ CPUها یکی است؛ فقط xray فرق می‌کند.

### Other files / فایل‌های دیگر
| File | |
|---|---|
| `install.sh` | installer alone (downloads the package and xray) / نصب‌کننده به‌تنهایی |
| `xray-<arch>.gz` + `.sha256` | xray-core alone, for your own mirror or `tools/push-xray.ps1` / فقط xray، برای mirror یا ارسال دستی |
| `SHA256SUMS` | checksums / چک‌سام‌ها |

Full guide / راهنمای کامل: [docs/INSTALL.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.md) · [docs/INSTALL.fa.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.fa.md)

xray-core (MPL-2.0) is the unmodified official binary — see `NOTICE.md`.
