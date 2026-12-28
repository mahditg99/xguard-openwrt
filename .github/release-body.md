## xguard @TAG@ — any OpenWrt router (22.03 → 25.12+)

> Verified on a real **Xiaomi AX3000T** (OpenWrt 24.10, aarch64) and in OpenWrt 22.03 / 23.05 / 24.10 / 25.12 rootfs images (packages install with their dependencies; all test suites pass). Keep a backup of your settings. / روی **Xiaomi AX3000T** واقعی (OpenWrt 24.10) و در ایمیج‌های OpenWrt 22.03 / 23.05 / 24.10 / 25.12 آزموده شده. از تنظیمات پشتیبان بگیرید.

### What's new in 3.x / تغییرات این نسخه
- **3.1.1: direct DNS servers are asked in order**, so a second server that does not know your internal names no longer takes over. / **DNSهای مستقیم به ترتیب پرسیده می‌شوند**؛ سرور دومی که نام‌های داخلی را نمی‌شناسد دیگر جای اولی را نمی‌گیرد.
- **3.1.0: works with xray-core 26.12.22** (important: older xguard versions cannot start that xray, and the `github` source takes the latest one). **If your VPN stopped after a reboot, update to this version.** / **سازگار با xray-core 26.12.22** (مهم: نسخه‌های قبلی xguard با آن اجرا نمی‌شوند و منبع `github` همیشه آخرین نسخه را می‌گیرد). **اگر VPN بعد از ریبوت بالا نیامد، به این نسخه به‌روزرسانی کنید.**
- **3.1.0: several DNS servers and DNS over HTTPS** for both the tunnel and the exempted domains, no extra packages; saving in the web UI works on OpenWrt 22.03. / **چند سرور DNS و DNS over HTTPS** هم برای تونل و هم برای دامنه‌های مستثنا، بدون بستهٔ اضافه؛ ذخیره از صفحهٔ وب روی OpenWrt 22.03 درست شد.
- **3.0.6: internal names from your own DNS server** (`dns_bypass` = a private address): the exempted domains are no longer dropped by dnsmasq's DNS-rebinding protection. / **نام‌های داخلی از DNS خودتان** (`dns_bypass` = آدرس خصوصی): محافظت DNS-rebinding دیگر دامنه‌های مستثنا را دور نمی‌ریزد.
- **3.0.5: downloads from GitHub work on every router** (*Update from GitHub*, `install.sh`, xray-core `github` source): OpenWrt's `uclient-fetch` stalls on github.com's long redirect headers, so they now go through GitHub's API. `install.sh` can be run from `raw.githubusercontent.com`. / **دانلود از GitHub روی همهٔ روترها کار می‌کند** (به‌روزرسانی از GitHub، `install.sh` و منبع `github` برای xray-core): `uclient-fetch` در OpenWrt روی هدرهای طولانی ریدایرکت github.com گیر می‌کرد؛ حالا از API خود GitHub می‌گیرند.
- **3.0.4: exempted domains work again with `router_mode vpn` (SSH nodes)** / **دامنه‌های مستثنا با `router_mode vpn` (نود SSH) دوباره کار می‌کنند.**
- **3.0.3: SSH key in the web UI** (*Nodes → SSH key*: create, add, show the public key). / **کلید SSH در صفحهٔ وب** (*نودها ← کلید SSH*).
- **3.0.2: version and self-update in the web UI** (*Settings → Version & update*: check GitHub for a new release, update from GitHub or from an uploaded `.ipk`/`.apk`). / **نمایش نسخه و به‌روزرسانی از صفحهٔ وب** (*تنظیمات ← نسخه و به‌روزرسانی*: بررسی نسخهٔ جدید در GitHub، به‌روزرسانی از GitHub یا از فایل `.ipk`/`.apk`).
- **3.0.2: the SSH client is installed with xguard** (`openssh-client`, `openssh-keygen`, `sshpass` are now dependencies). Before, SSH-tunnel nodes silently did not start unless `--with-ssh` was used. Upgrading from 3.0.x installs them. / **کلاینت SSH همراه xguard نصب می‌شود** (`openssh-client`، `openssh-keygen`، `sshpass` حالا وابستگی‌اند). قبلاً بدون `--with-ssh` نود SSH بی‌صدا راه نمی‌افتاد. ارتقا از 3.0.x آن‌ها را نصب می‌کند.
- **3.0.1: the router's own traffic through the VPN** (`router_mode vpn`, off by default): opkg, NTP and wget on the router go through xray like a device. / **ترافیک خود روتر از VPN** (`router_mode vpn`، پیش‌فرض خاموش).
- **Web UI in Persian and English:** a `FA / EN` switch (also on the login screen); the page turns right-to-left or left-to-right and dates follow the language. Persian stays the default. / **صفحهٔ وب فارسی و انگلیسی:** دکمهٔ `FA / EN` (در صفحهٔ ورود هم)؛ جهت صفحه و تاریخ‌ها با زبان عوض می‌شوند. پیش‌فرض فارسی است.
- **New look:** sidebar (bottom bar on phones), light and dark theme, and a Status tab that draws the route traffic takes (devices → kill-switch → xray → node), so you see at a glance that the direct route stays closed when the tunnel drops. The Vazirmatn font is bundled (no CDN, works offline). / **ظاهر جدید:** منوی کناری (در موبایل نوار پایین)، حالت روشن و تاریک، و تب وضعیت که مسیر ترافیک را نشان می‌دهد (دستگاه‌ها ← kill-switch ← xray ← نود)، پس پیداست که با قطع تونل راه مستقیم بسته می‌ماند. فونت وزیرمتن همراه صفحه است (بدون CDN، بدون اینترنت هم کار می‌کند).
- **Light install (from 2.0.1):** the package is ~130 KB and the same for every CPU; xray is a separate per-CPU file and lives in RAM by default; the SSH client is installed with the package since 3.0.2. The per-CPU bundles of 2.0.0 are gone. / **نصب سبک (از 2.0.1):** بسته حدود ۱۳۰ کیلوبایت و برای همهٔ CPUها یکی است؛ xray فایل جدای هر CPU است و به‌طور پیش‌فرض در RAM می‌ماند؛ کلاینت SSH از 3.0.2 همراه بسته نصب می‌شود. بسته‌های سنگین هر CPU در 2.0.0 حذف شدند.
- **Upgrading from 2.x:** installing just the new package keeps your settings (`opkg install xguard_@IPKVER@-1_all.ipk`); from 3.0.2 the SSH client is installed with it. / **ارتقا از 2.x:** نصب فقط بستهٔ جدید تنظیمات را نگه می‌دارد؛ از 3.0.2 کلاینت SSH هم همراهش نصب می‌شود.

Full list / فهرست کامل: [CHANGELOG.md](https://github.com/OWNER/REPO/blob/@TAG@/CHANGELOG.md)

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
sh /tmp/install.sh            # --storage ram|flash|system   --keep-dnsmasq
```
**GitHub blocked on the router / GitHub روی روتر بسته است:** on a PC download `install.sh`, the package for your OpenWrt and `xray-<arch>.gz` + `.sha256` for your CPU; copy all four into one directory on the router (`scp -O`) and run `sh install.sh` there. The router still needs its OpenWrt feeds (downloads.openwrt.org) for the dependencies. / روی PC فایل `install.sh`، بستهٔ نسخهٔ OpenWrt خود و `xray-<arch>.gz` با `.sha256` را بگیرید، هر چهار فایل را در یک پوشه روی روتر کپی کنید و همان‌جا `sh install.sh` را اجرا کنید. روتر برای وابستگی‌ها همچنان به مخزن OpenWrt نیاز دارد.

**Small flash (e.g. Xiaomi 4A Gigabit, 16 MB) / فلش کم:** `sh install.sh --keep-dnsmasq` (keeps the stock dnsmasq, saves ~1.5 MB). xguard needs about 1.5 MB of flash (the SSH client, 5 MB, is **not** installed unless you pass `--with-ssh`). / حدود ۱٫۵ مگابایت فلش لازم است (کلاینت SSH با ۵ مگابایت فقط با `--with-ssh` نصب می‌شود).

Then open `http://<router>/xguard/`. / بعد `http://<router>/xguard/` را باز کنید.

### Other files / فایل‌های دیگر
`SHA256SUMS` — checksums of every file / چک‌سام همهٔ فایل‌ها.

Full guide / راهنمای کامل: [docs/INSTALL.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.md) · [docs/INSTALL.fa.md](https://github.com/OWNER/REPO/blob/@TAG@/docs/INSTALL.fa.md)

xray-core (MPL-2.0) is the unmodified official binary — see `NOTICE.md`.
