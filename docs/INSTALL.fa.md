# راهنمای نصب

🇮🇷 فارسی · 🇬🇧 [English](INSTALL.md) · [← README](../README.fa.md)

xguard یک **بسته** است که روی روتری نصب می‌شود که از قبل OpenWrt دارد. فریمور شما را عوض نمی‌کند: شبکه، Wi‑Fi و بسته‌های دیگر همان‌طور می‌مانند. مدیر بستهٔ روتر هر چیزی را که xguard لازم دارد از مخزن بسته‌های خود روتر نصب می‌کند.

## ۰. پیش‌نیازها

| | |
|---|---|
| OpenWrt | **22.03، 23.05، 24.10 یا 25.12** (و بعدتر). 22.03 تا 24.10 از `opkg` استفاده می‌کنند ← فایل `.ipk`؛ 25.12 به بعد از `apk` ← فایل `.apk`. OpenWrt 21.02 و قدیمی‌تر پشتیبانی نمی‌شوند: `ucode` و `firewall4` ندارند که xguard روی آن‌ها ساخته شده. |
| روتر | هر مدلی که OpenWrt پشتیبانی می‌کند، با هر CPU (MIPS، ARM، AArch64، x86، RISC-V). xray-core خودکار برای CPU روتر دانلود می‌شود. آزموده‌شده: **Xiaomi AX3000T** (MediaTek Filogic، aarch64، ۲۵۶ مگابایت)، **Xiaomi 4A Gigabit** (MT7621، mipsel، ۱۲۸ مگابایت). |
| RAM | حداقل ۱۲۸ مگابایت. با ۱۲۸ مگابایت اگر می‌شود xray را روی فلش بگذارید (بخش ۴)، وگرنه در RAM با zram. |
| فلش | حدود **۳ تا ۵ مگابایت** جای خالی برای xguard و وابستگی‌هایش (`df -h /overlay`). نگه‌داشتن خود xray روی فلش **۲۵ تا ۳۵ مگابایت** دیگر می‌خواهد. |
| اینترنت | روتر باید به مخزن بسته‌هایش دسترسی داشته باشد (`opkg update` / `apk update` کار کند) و ساعتش درست باشد. |
| نود VPN | لینک `vless://` / `vmess://` / `trojan://` / `ss://` / `socks://`، یا JSON خام outbound برای xray، یا یک سرور SSH. |

قبل از شروع از تنظیمات پشتیبان بگیرید:
```sh
ssh root@<router> 'sysupgrade -b /tmp/backup.tar.gz && cat /tmp/backup.tar.gz' > router-backup.tar.gz
```
(رمزهای Wi‑Fi در آن است — جایی منتشرش نکنید.)

## ۱. نصب

### الف) با نصب‌کننده (پیشنهادی)

روی روتر (با SSH و کاربر root)، با دسترسی به اینترنت:

```sh
wget -O /tmp/install.sh https://github.com/mahditg99/xguard-openwrt/releases/latest/download/install.sh
sh /tmp/install.sh
```
**اگر GitHub روی روتر بسته است** (در ایران رایج است): روی PC بستهٔ مخصوص CPU روترتان را از [آخرین Release](../../../releases/latest) بگیرید — `xguard-<tag>-<arch>.tar.gz`؛ دستور `grep DISTRIB_ARCH /etc/openwrt_release` روی روتر می‌گوید کدام (جدول در یادداشت Release: `aarch64_…` ← `arm64-v8a`، `mipsel_…` ← `mips32le`، `mips_…` ← `mips32`، `arm_cortex-a…` ← `arm32-v7a`، `x86_64` ← `64`). هر دو بستهٔ نصبی، `install.sh` و xray-core مخصوص همان CPU در آن است:
```sh
scp -O xguard-<tag>-<arch>.tar.gz root@<router>:/tmp/
ssh root@<router> 'cd /tmp && tar xzf xguard-<tag>-<arch>.tar.gz && cd xguard-<tag>-<arch> && sh install.sh'
```
در این حالت نصب‌کننده از بسته و xray محلی استفاده می‌کند؛ روتر فقط برای وابستگی‌ها به مخزن بسته‌های OpenWrt نیاز دارد.

نصب‌کننده:
1. نسخهٔ OpenWrt را بررسی می‌کند و `opkg` یا `apk` را انتخاب می‌کند؛
2. فهرست بسته‌ها را به‌روز می‌کند؛
3. `dnsmasq` را با **`dnsmasq-full`** عوض می‌کند (فایل `/etc/config/dhcp` دقیقاً همان‌طور که بود می‌ماند؛ همه چیز قبل از حذف نسخهٔ قبلی دانلود می‌شود)؛
4. xguard **و همهٔ وابستگی‌هایش** را نصب می‌کند (ماژول‌های `ucode`، `rpcd-mod-ucode`، `uhttpd-mod-ubus`، `kmod-nft-tproxy`، `ip-full`، `zram-swap`، `openssh-client`، `sshpass`، `unzip`، …)؛
5. xray-core را برای CPU همین روتر دانلود می‌کند (از GitHub، یا اگر GitHub بسته است از مخزن بسته‌های روتر)؛
6. آدرس صفحهٔ وب را نشان می‌دهد.

هنوز چیزی فعال نشده: تا xguard را روشن نکنید هیچ ترافیکی دست نمی‌خورد.

گزینه‌ها (`sh install.sh --help`):

| گزینه | |
|---|---|
| `--storage ram\|flash\|system` | محل نگهداری xray (بخش ۴)؛ پیش‌فرض `ram` |
| `--no-xray` | xray الان دانلود نشود (وقتی xguard را روشن کنید دانلود می‌شود) |
| `--keep-dnsmasq` | همان `dnsmasq` ساده بماند (پایین را ببینید) |

با `wget … | sh -s -- --storage flash` هم می‌شود گزینه داد.

### ب) دستی

```sh
# OpenWrt 22.03 / 23.05 / 24.10
opkg update
opkg remove dnsmasq && opkg install dnsmasq-full     # اختیاری ولی پیشنهادی، پایین را ببینید
opkg install /tmp/xguard_*_all.ipk

# OpenWrt 25.12 به بعد
apk update
apk add dnsmasq-full                                 # در یک مرحله جای dnsmasq را می‌گیرد
apk add --allow-untrusted /tmp/xguard-*.apk          # این بسته را OpenWrt امضا نکرده
```
(`opkg remove dnsmasq` برای لحظه‌ای DNS/DHCP را قطع می‌کند؛ اگر اتصال ناپایدار است اول `dnsmasq-full` را با `opkg download` بگیرید.)

**چرا dnsmasq-full؟** فقط این نسخه می‌تواند آدرس *دامنه‌های* مستثنا / مسدودشده برای یک کاربر را همان لحظهٔ پاسخ DNS در مجموعه‌های nftables بگذارد. با `dnsmasq` ساده هم xguard کار می‌کند: این آدرس‌ها چند ثانیه بعد از روی لاگ DNS اضافه می‌شوند؛ یعنی اولین اتصال به یک دامنهٔ مستثنا ممکن است هنوز از تونل برود، و مسدودسازی دامنه برای یک کاربر روی ترافیک *مستقیم* چند ثانیه دیرتر اعمال می‌شود (ترافیک VPN بلافاصله توسط xray بررسی می‌شود).

## ۲. پیکربندی (صفحهٔ وب)

**`http://<router>/xguard/`** را باز کنید و با `root` وارد شوید. اگر LuCI نصب است، همین صفحه زیر **Services → xguard VPN** هم هست.

1. **نودها** ← *افزودن نود*: لینک را بچسبانید (با *بررسی لینک*)، یا *JSON خام xray* / *SSH tunnel* را انتخاب کنید. یک نود را «اصلی» کنید؛ بقیه برای failover (به ترتیب فهرست) هستند.
2. **شبکه و دستگاه‌ها** ← سیاست پیش‌فرض (*همه مستقیم* یا *همه VPN*) را انتخاب کنید و اینترفیس‌ها / دستگاه‌ها را **VPN**، **مستقیم** یا **مسدود** کنید. نام اینترفیس‌ها همان نام کرنل است (`phy0-ap0` = اولین Wi‑Fi، `lan1`، `lan2`، … در سوییچ‌های DSA؛ `wlan0`، `eth0.1` در روترهای قدیمی‌تر).
3. *(اختیاری)* **مسدودسازی** (برای همه یا برای هر کاربر)، **محدودیت و سهمیه**، **تنظیمات**.
4. **فعال** (بالا) را روشن کنید. از این لحظه kill-switch از همهٔ دستگاه‌های VPN/مسدود محافظت می‌کند.

اینترفیس‌های WAN (رو به اینترنت) از روی فایروال تشخیص داده می‌شوند: شبکه‌های zone دارای masquerade — پورت WAN، PPPoE، اتصال Wi‑Fi کلاینت (`wwan`)، اینترنت گوشی با USB… دستور `xguardctl wan` آن‌ها را نشان می‌دهد؛ در *تنظیمات ← اینترفیس‌های WAN* می‌توانید دستی تعیینشان کنید.

معادل خط فرمان: [CONFIGURATION.fa.md](CONFIGURATION.fa.md).

## ۳. بررسی

```sh
xguardctl status        # status=running، alive=1، delay=…، xray_where=ram|flash|system
```
- از دستگاهی که از VPN رد می‌شود: IP عمومی باید IP سرور VPN باشد (`curl https://ifconfig.me`).
- **آزمون kill-switch:** روی روتر `touch /tmp/xguard/hold; xguardctl restart`. دستگاه‌های VPN باید کاملاً بی‌اینترنت شوند (`status` می‌شود `updating`). با `rm /tmp/xguard/hold` خودش برمی‌گردد.
- حافظه را زیر نظر بگیرید: `xguardctl status` (`rss_kb`، `avail_kb`) و `free -m`.

## ۴. محل نگهداری xray (RAM، فلش یا سیستم)

xray-core برنامه‌ای ۲۵ تا ۳۵ مگابایتی است. شما تعیین می‌کنید کجا نگه داشته شود (صفحهٔ وب ← *تنظیمات ← محل نگهداری xray*، یا `uci set xguard.main.xray_storage=…`):

| `xray_storage` | مسیر | مزیت | عیب |
|---|---|---|---|
| `ram` *(پیش‌فرض)* | `/tmp/xguard/xray` | چیزی روی فلش نوشته نمی‌شود؛ با فلش خیلی کم هم کار می‌کند | همیشه حدود ۳۰ تا ۳۵ مگابایت RAM می‌گیرد؛ بعد از هر ریبوت دوباره دانلود می‌شود |
| `flash` | `/usr/share/xguard/xray` | بعد از ریبوت می‌ماند (دانلود در بوت لازم نیست)؛ همان RAM آزاد می‌شود (کرنل برنامه را به‌اندازهٔ نیاز از فلش می‌خواند) | ۲۵ تا ۳۵ مگابایت جای خالی فلش لازم است |
| `system` | `xray_path`، پیش‌فرض `/usr/bin/xray` | از xray‌ای استفاده می‌کند که خودتان نصب کرده‌اید (مثلاً بستهٔ `xray-core`) | xguard آن را به‌روز نمی‌کند؛ نسخهٔ مخزن ممکن است قدیمی باشد و با سرور شما کار نکند |

با تغییر محل، فایلی که دارید (اگر جا باشد) به محل جدید منتقل می‌شود و xray یک بار ری‌استارت می‌شود. اگر فلش جا نداشته باشد، xguard xray را در RAM نگه می‌دارد و در وضعیت نشان می‌دهد (`xray_where=ram`). با حذف بسته، باینری‌ای که xguard دانلود کرده پاک می‌شود (باینری `system` هرگز).

## ۵. رساندن xray به روتر

روتر xray را خودش دانلود می‌کند — هنگام نصب، وقتی xguard روشن شود و باینری نباشد، بعد از ریبوت در حالت `ram`، و با `xguardctl update-xray`. منابع (`list source`، صفحهٔ وب ← *تنظیمات*) به ترتیب و تا بی‌نهایت با فاصلهٔ رو به افزایش امتحان می‌شوند:

| منبع | |
|---|---|
| `github` | آخرین نسخهٔ رسمی Xray-core برای این CPU (`github:v26.1.1` = همان نسخه)؛ با فایل `.dgst` خود پروژه بررسی می‌شود |
| `feed` | بستهٔ `xray-core` از مخزن بسته‌های روتر (فقط فایل xray برداشته می‌شود، بسته نصب نمی‌شود). جایی که GitHub بسته است کار می‌کند؛ نسخه‌اش ممکن است قدیمی‌تر باشد (22.03: 1.8.x). |
| `https://host/path/xray-{arch}.gz` | mirror خودتان؛ `{arch}` با نام نسخهٔ مخصوص این روتر جایگزین می‌شود (`xguardctl arch`: `arm64-v8a`، `mips32le`، `arm32-v7a`، …). `<url>.sha256` باید sha256 فایل **باز‌شده** را داشته باشد. فایل‌ها برای همهٔ CPUها: `tools/build-xray.sh`. |
| `ssh://user@host[:port]/path/xray-{arch}.gz` | سرور خودتان با SSH (کلید `/etc/xguard/id_ed25519`، `xguardctl genkey`)؛ ابزار محدودشده در [`tools/mirror/`](../tools/mirror) |

پیش‌فرض: اول `github`، بعد `feed`. وقتی xguard روشن است DNS روتر از تونل می‌گذرد که هنگام دانلود قطع است؛ برای همین xguard فقط دامنه‌های دانلود را، فقط در مدت دانلود، از DNS ارائه‌دهندهٔ اینترنت resolve می‌کند.

**ارسال از PC** وقتی روتر نمی‌تواند چیزی دانلود کند:
```powershell
powershell -File tools\push-xray.ps1 -Router <router>      # ویندوز: CPU را از روتر می‌پرسد، دانلود می‌کند، می‌فرستد
```
```sh
cat xray-<arch>.gz | ssh root@<router> "xguardctl push-xray $(cut -d' ' -f1 xray-<arch>.gz.sha256)"
```
Release فایل‌های `xray-<arch>.gz` را برای CPUهای رایج دارد.

`xguardctl fetch-xray` همین الان دانلود می‌کند (حتی وقتی xguard خاموش است).

## ۶. به‌روزرسانی

- **xguard:** `install.sh` نسخهٔ جدید را دوباره اجرا کنید (یا بستهٔ جدید را با `opkg install` / `apk add --allow-untrusted` نصب کنید). `/etc/config/xguard` حفظ می‌شود.
- **xray-core:** `xguardctl update-xray` (یا دکمهٔ آن در *وضعیت*)، یا ارسال نسخهٔ جدید.
- **sysupgrade خود OpenWrt:** بسته‌هایی که اضافه کرده‌اید با sysupgrade نمی‌مانند. بعد از آن xguard را دوباره نصب کنید (اگر `/etc/config/xguard` را نگه داشته باشید تنظیمات برمی‌گردد).

## ۷. خاموش کردن اضطراری / حذف

```sh
xguardctl disable                 # kill-switch و تغییر DNS ظرف حدود ۵ ثانیه برداشته می‌شود
/usr/sbin/xguardd unguard         # همین کار، فوراً، حتی اگر ناظر از کار افتاده باشد
opkg remove xguard                # یا: apk del xguard   (kill-switch، تغییر DNS و قانون مسیریابی هم حذف می‌شود)
```
وابستگی‌ها نصب می‌مانند؛ اگر خواستید دستی حذفشان کنید (`dnsmasq-full` ← `dnsmasq` فقط اگر مطمئنید لازمش ندارید).

## ۸. پراکسی‌های شفاف دیگر

xguard را همزمان با passwall، passwall2، OpenClash یا homeproxy روشن استفاده نکنید: همه DNS و فایروال را در اختیار می‌گیرند. اول دیگری را خاموش کنید (نصب‌کننده اگر یکی روشن باشد هشدار می‌دهد). نصب بودنشان در حالت خاموش مشکلی ندارد.
