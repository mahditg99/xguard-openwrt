# ساخت و انتشار

🇮🇷 فارسی · 🇬🇧 [English](BUILD.md) · [← README](../README.fa.md)

## ساختار مخزن

```
files/    محتوای بسته: دقیقاً همان چیزی که روی روتر نصب می‌شود (shell، ucode، صفحهٔ وب) - مستقل از معماری
tools/    build-ipk.sh  build-apk.sh  stage-files.sh  pkg-*.sh  install.sh  build-release.sh
          build-xray.{sh,ps1}  push-xray.ps1  mirror/
tests/    test-features.sh  test-acct.sh  sim-supervisor.sh  xguard.sample (نمونهٔ کانفیگ)
docs/     همین مستندات (انگلیسی + فارسی)
.github/  workflowها: ci (نحو + همهٔ آزمون‌ها روی OpenWrt 22.03/23.05/24.10/25.12)، release (با هر تگ)
```

xguard فقط shell + ucode + HTML است، پس **یک** بسته برای همهٔ روترها و CPUها کافی است. فقط xray-core برای هر CPU جداست و روتر خودش آن را دانلود می‌کند.

## انتشار Release در GitHub

1. وقتی از **ویندوز** commit می‌کنید، اسکریپت‌ها را برای لینوکس اجرایی نگه دارید: بعد از `git add -A`:
   `git update-index --chmod=+x tools/*.sh tools/mirror/*.sh tests/*.sh files/usr/sbin/* files/usr/libexec/xguard/fetch files/etc/init.d/xguard files/etc/uci-defaults/90-xguard`
2. تگ بزنید و push کنید:
   ```sh
   git tag v2.0.0
   git push origin v2.0.0
   ```
3. workflow به نام **release** این‌ها را می‌سازد و منتشر می‌کند:
   | فایل | |
   |---|---|
   | `xguard_<ver>-1_all.ipk` | OpenWrt 22.03 / 23.05 / 24.10 (opkg) |
   | `xguard-<ver>-r1.apk` | OpenWrt 25.12 به بعد (apk؛ بدون امضا ← `apk add --allow-untrusted`) |
   | `install.sh` | نصب‌کننده، با نام همین مخزن و تگ |
   | `xguard-<tag>-<arch>.tar.gz` | یک بسته برای هر CPU (۱۲ تا): هر دو بستهٔ نصبی + `install.sh` + xray همان CPU — نصب آفلاین روی روتری که به GitHub دسترسی ندارد |
   | `xray-<arch>.gz`، `.sha256`، `xray.version` | Xray-core رسمی برای همهٔ CPUها (mips32le، mips32، mips64(le)، arm64-v8a، arm32-v7a/v6/v5، 64، 32، riscv64، loong64) — برای mirror و `push-xray` |
   | `SHA256SUMS` | |

   تگ‌هایی که با `v0.` شروع می‌شوند یا `-rc` دارند *pre-release* علامت می‌خورند. *Actions → release → Run workflow* بدون تگ دوباره می‌سازد (ورودی‌های `tag` و `xray`).

## ساخت روی سیستم خودتان

```sh
tools/build-ipk.sh v2.0.0 release        # bash، GNU tar، gzip
tools/build-apk.sh v2.0.0 release        # apk-tools 3 ("apk mkpkg") لازم دارد، وگرنه در کانتینر alpine:3.23 اجرا می‌شود (docker)
tools/build-release.sh v2.0.0 owner/repo # همهٔ این‌ها + install.sh + فایل‌های xray (با XRAY=0 فایل‌های xray ساخته نمی‌شوند)
```
روی لینوکس و در Git Bash ویندوز (با Docker Desktop برای apk) کار می‌کند. باینری `apk` خود OpenWrt بدون `mkpkg` ساخته شده؛ apk-tools 3 در Alpine آن را دارد.

محتوای هر دو بسته:
- محتوای `files/` (`tools/stage-files.sh` دسترسی‌ها را تنظیم و نسخه را درج می‌کند)،
- فهرست وابستگی‌ها از `tools/pkg-meta.sh`،
- اسکریپت‌های بعد از نصب / قبل از حذف: `default_postinst` / `default_prerm` خود OpenWrt (فعال‌سازی و اجرای سرویس، اجرای `uci-defaults`) به‌علاوهٔ `tools/pkg-postinst.sh` / `pkg-prerm.sh`. بستهٔ apk مثل بسته‌های apk خود OpenWrt فایل‌های `/lib/apk/packages/xguard.list` و `.conffiles` را هم دارد.

`dnsmasq-full` عمداً جزو وابستگی‌ها نیست: با `dnsmasq` از پیش نصب‌شده تداخل دارد و `opkg install` ساده را شکست می‌دهد. `install.sh` آن را جایگزین می‌کند.

### فایل‌های xray (اختیاری)

```sh
tools/build-xray.sh v26.11.9 dist                          # همهٔ CPUها  ← dist/xray-<arch>.gz (+ .sha256)
ARCHES="arm64-v8a mips32le" tools/build-xray.sh latest dist
powershell -File tools\build-xray.ps1 -Arch arm64-v8a      # ویندوز، یک CPU
```
هر zip رسمی با فایل `.dgst` پروژه بررسی می‌شود؛ برای MIPS ۳۲ بیتی نسخهٔ soft-float برداشته می‌شود (userland MIPS در OpenWrt soft-float است).

## آزمون‌ها

هر سه مجموعه مولدهای ucode و ناظر **واقعی** را در محیطی ایزوله زیر `/tmp` با `nft`، `ip`، `uci` ساختگی اجرا می‌کنند و هرگز به تنظیمات شبکه دست نمی‌زنند. روی روتر، یا روی PC در کانتینرهای rootfs خود OpenWrt اجرا کنید (CI همین کار را می‌کند):

```sh
for v in 22.03.7 23.05.5 24.10.4 25.12.0; do
  docker run --rm -v "$PWD:/x:ro" openwrt/rootfs:x86-64-$v sh -c '
    mkdir -p /var/lock /tmp/xgsim/lib /tmp/xgacct/lib /tmp/xgfeat/lib
    for d in xgsim xgacct xgfeat; do cp /x/files/usr/lib/xguard/* /tmp/$d/lib/; done
    cp /x/files/usr/sbin/xguardd /tmp/xgsim/lib/
    sh /x/tests/test-features.sh; sh /x/tests/test-acct.sh; sh /x/tests/sim-supervisor.sh'
done
```

| مجموعه | چه چیزی |
|---|---|
| `test-features.sh` | مسدودسازی هر کاربر (nft، xray، گروه‌بندی nftset در dnsmasq)، مسیر xray در هر حالت، نگاشت CPU به نسخهٔ Xray، تشخیص WAN، سقف حافظه |
| `test-acct.sh` | شمارش مصرف، سهمیه، گزارش، ماندگاری |
| `sim-supervisor.sh` | ناظر: guard، failover، ری‌استارت پس از کرش، hold/به‌روزرسانی، غیرفعال‌سازی |

بررسی کانفیگ تولیدشدهٔ xray با باینری واقعی:
```sh
XGUARD_CONFDIR=<پوشه‌ای که فایلی به نام xguard دارد> ucode files/usr/lib/xguard/gen.uc xray <node-id> > cfg.json
xray run -test -c cfg.json
```

## نکات سازگاری (برای مشارکت‌کنندگان)

- **ucode نسخهٔ 2022 (OpenWrt 22.03):** `cursor.foreach()` بسته را لود نمی‌کند — همیشه از `xg_cursor()` در `core.uc` استفاده کنید (که `load()` را صدا می‌زند)؛ تابع `slice()` وجود ندارد — از `aslice()` استفاده کنید؛ `json(null)` خطا می‌دهد. هر تابع باید قبل از تابعی که صدایش می‌زند تعریف شود (hoisting نیست).
- **کانفیگ xray:** outboundها به شکل کلاسیک `vnext` / `servers` تولید می‌شوند (`compat_outbound()` در `core.uc`) که همهٔ نسخه‌های xray آن را می‌خوانند؛ شکل تخت فقط درونی است (خوانندهٔ لینک، صفحهٔ وب).
- **busybox** این‌ها را ندارد: `pkill`، `nc -w`، `unzip`، `sleep` اعشاری؛ `kill -0` روی zombie هم موفق است — از `pid_alive` استفاده کنید. الگوی `pgrep -f` نباید با خط فرمان خود فراخوان مطابقت کند.
- **uclient-fetch** شکست در resolve نام را «Operation not permitted» گزارش می‌کند. وقتی xguard روشن است روتر از تونل resolve می‌کند؛ دانلودکننده در مدت دانلود از طریق فایل servers در dnsmasq (`/tmp/xguard/dnsmasq.servers`) برای هر دامنه upstream جدا اضافه می‌کند.
- `gen.uc xray|nft|lockdown|nftsets|wanifs|arch|xraybin|…` فایل `/etc/config/xguard` را به JSON xray و قوانین nftables تبدیل می‌کند؛ `links.uc` لینک‌ها را می‌خواند؛ `acctlib.uc` شمارش مصرف را انجام می‌دهد؛ صفحهٔ وب یک فایل ایستا است که از راه `/ubus` با افزونهٔ `xguard.uc` در `rpcd` حرف می‌زند.
