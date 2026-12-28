# Changelog / تاریخچهٔ تغییرات

## 3.1.1 — direct DNS servers are asked in order / پرسیدن DNSهای مستقیم به ترتیب

**EN**
- **Fix:** with several plain servers in `dns_bypass`, dnsmasq asked more than one at once and kept using the one that answered first. If only your own server knows your internal names, the other one's "no such name" could win and those names stopped opening. The servers are now asked in the order of the list (dnsmasq `strictorder`; your own value is restored when it is no longer needed). The next server is used only when the one before does not answer.
- Put your internal DNS server first. Any server after it should know the same names: "no such name" is an answer, also during a hiccup of the first server.

**FA**
- **رفع اشکال:** با چند سرور معمولی در `dns_bypass`، ‏dnsmasq همزمان از بیش از یکی می‌پرسید و سراغ همان که زودتر جواب داده بود می‌رفت. اگر نام‌های داخلی را فقط DNS خودتان بشناسد، «چنین نامی وجود ندارد» از سرور دیگر می‌توانست برنده شود و آن نام‌ها باز نمی‌شدند. حالا سرورها به ترتیب لیست پرسیده می‌شوند (`strictorder` در dnsmasq؛ وقتی لازم نباشد مقدار قبلی شما برمی‌گردد) و بعدی فقط وقتی به کار می‌آید که قبلی جواب ندهد.
- DNS داخلی را اول بنویسید. سرورهای بعدی هم باید همان نام‌ها را بشناسند: «وجود ندارد» هم جواب است، حتی در یک مکث کوتاه سرور اول.

## 3.1.0 — works with xray 26.12.22, several DNS servers, DNS over HTTPS / سازگار با xray 26.12.22، چند سرور DNS و DNS over HTTPS

**EN**
- **Fix (important):** xray-core **26.12.22** removed the old `vnext` / `servers` way of writing a node, which xguard used for every node type: xray refused the configuration and the VPN did not come up. The `github` source always takes the latest xray, so a router that keeps xray in RAM got it at the next reboot. xguard now writes the form the installed xray understands (the new one from 26.12, the old one before). JSON nodes written with `vnext` / `servers` are converted (one server with one user). If you pinned `github:v26.11.9` as a workaround, you can go back to `github`.
- Note: xray 26.12.22 itself refuses a VLESS node without TLS/REALITY or encryption on a public IP address.
- **Fix:** on OpenWrt **22.03** the web UI reported success but saved nothing. A save that cannot be written is now reported as an error.
- `dns_remote` (through the tunnel) and `dns_bypass` (direct, for the exempted domains) take **several servers**, one per line in the web UI. Types: plain IP (`1.1.1.1`, `1.1.1.1:5353`), `tcp://` and **DNS over HTTPS** (`https://1.1.1.1/dns-query`). No new packages. Existing single-value configs keep working.
- With an SSH node (no UDP) a plain IP in `dns_remote` is asked over TCP.
- A `tcp://` or `https://` entry in `dns_bypass` is asked by xray, so the exempted domains then need xray to be running (the web UI says so). Plain IPs still work while xray is down.
- **Fix:** an `https://` address in `dns_bypass` was accepted and written into dnsmasq's configuration, where it is invalid: dnsmasq did not start and the whole network lost DNS. Entries are now checked when saving, and only plain servers are given to dnsmasq.

**FA**
- **رفع اشکال (مهم):** ‏xray-core نسخهٔ **26.12.22** قالب قدیمی نوشتن نود (`vnext` / `servers`) را حذف کرد و xguard همهٔ نودها را با همان می‌نوشت: xray تنظیمات را رد می‌کرد و VPN بالا نمی‌آمد. منبع `github` همیشه آخرین xray را می‌گیرد، پس روتری که xray را در RAM نگه می‌دارد با ریبوت بعدی به آن می‌رسید. حالا xguard قالبی را می‌نویسد که xray نصب‌شده می‌فهمد (از 26.12 قالب جدید، قبل از آن قالب قدیمی). نودهای JSON با `vnext` / `servers` هم تبدیل می‌شوند (یک سرور با یک کاربر). اگر موقتاً `github:v26.11.9` گذاشته‌اید، می‌توانید به `github` برگردید.
- توجه: خود xray 26.12.22 نود VLESS بدون TLS/REALITY یا رمزنگاری را روی IP عمومی نمی‌پذیرد.
- **رفع اشکال:** روی OpenWrt **22.03** صفحهٔ وب پیام موفقیت می‌داد ولی چیزی ذخیره نمی‌شد. حالا اگر نوشتن ممکن نباشد خطا نشان داده می‌شود.
- `dns_remote` (از داخل تونل) و `dns_bypass` (مستقیم، برای دامنه‌های مستثنا) **چند سرور** می‌پذیرند؛ در صفحهٔ وب هر خط یکی. انواع: IP معمولی (`1.1.1.1`، `1.1.1.1:5353`)، `tcp://` و **DNS over HTTPS** (`https://1.1.1.1/dns-query`). بستهٔ جدیدی لازم نیست. تنظیمات تک‌مقداری قبلی همچنان کار می‌کند.
- با نود SSH (که UDP ندارد) IP معمولی در `dns_remote` با TCP پرسیده می‌شود.
- ورودی `tcp://` یا `https://` در `dns_bypass` را xray می‌پرسد، پس دامنه‌های مستثنا در این حالت به روشن بودن xray نیاز دارند (صفحهٔ وب هشدار می‌دهد). IP معمولی مثل قبل با xray خاموش هم کار می‌کند.
- **رفع اشکال:** آدرس `https://` در `dns_bypass` پذیرفته و در تنظیمات dnsmasq نوشته می‌شد که آنجا نامعتبر است: dnsmasq بالا نمی‌آمد و DNS کل شبکه قطع می‌شد. حالا ورودی‌ها هنگام ذخیره بررسی می‌شوند و فقط سرورهای معمولی به dnsmasq داده می‌شوند.

## 3.0.6 — internal names from your own DNS server / نام‌های داخلی از DNS خودتان

**EN**
- **Fix:** exempted ("whitelist") domains served by a DNS server of your own that answers with private addresses (for example `*.corp.internal` → `192.168.x.x`, `dns_bypass` = that server) did not resolve: dnsmasq's DNS-rebinding protection dropped the answers (`possible DNS-rebind attack detected` in the system log). When `dns_bypass` is a **private** IPv4 address, xguard now takes the exempted domains out of that protection (dnsmasq `rebind_domain`), and removes its entries again when a domain leaves the list, `dns_bypass` changes, or xguard is stopped or removed. Entries you added yourself are never touched. With a public or empty `dns_bypass` the protection stays as it was.
- Note: this covers **every** domain in the list, including a suffix such as `*.ir`. That server is trusted to return private addresses for them.

**FA**
- **رفع اشکال:** دامنه‌های مستثنا («لیست سفید») که DNS خودتان برایشان آدرس خصوصی برمی‌گرداند (مثلاً `*.corp.internal` ← `192.168.x.x` و `dns_bypass` = همان سرور) باز نمی‌شدند: محافظت DNS-rebinding در dnsmasq جواب‌ها را دور می‌ریخت (پیام `possible DNS-rebind attack detected` در لاگ سیستم). حالا وقتی `dns_bypass` یک IPv4 **خصوصی** باشد، xguard دامنه‌های مستثنا را از این محافظت خارج می‌کند (`rebind_domain` در dnsmasq) و وقتی دامنه از لیست برداشته شود، `dns_bypass` عوض شود یا xguard متوقف یا حذف شود، ورودی‌های خودش را پاک می‌کند. به ورودی‌هایی که خودتان اضافه کرده‌اید دست نمی‌زند. با `dns_bypass` عمومی یا خالی، محافظت مثل قبل می‌ماند.
- توجه: این شامل **همهٔ** دامنه‌های لیست می‌شود، از جمله پسوندی مثل `*.ir`؛ یعنی به آن سرور اعتماد می‌شود که برایشان آدرس خصوصی بدهد.

## 3.0.5 — "Update from GitHub" downloads through the API / دانلود به‌روزرسانی از GitHub از راه API

**EN**
- **Fix:** *Update from GitHub* failed with `download failed` on routers where `github.com` "does not open". It was not a block: OpenWrt's `uclient-fetch` stalls on HTTPS responses with long headers (about 5 KB and more; reproduced against a neutral server, with and without the tunnel), and GitHub's `github.com` redirects carry such headers. The update now downloads the package and `SHA256SUMS` from GitHub's API (`api.github.com/.../releases/assets/<id>` with `Accept: application/octet-stream`), whose answers are short; the old address stays as a fallback. The checksum check is unchanged.
- Same fix elsewhere: the `github` xray-core source (`fetch`) and `install.sh` (package download) now go through the API first, then the old address; all three also try `curl` or GNU `wget` when the router has one (`/usr/lib/xguard/ghlib.sh`). `install.sh` can be run straight from `raw.githubusercontent.com/.../main/tools/install.sh` (it then finds the latest release by itself); the documented install command uses that address.

**FA**
- **رفع اشکال:** *به‌روزرسانی از GitHub* روی روترهایی که «github.com باز نمی‌شود» با `download failed` شکست می‌خورد. مسدودی نبود: `uclient-fetch` در OpenWrt روی پاسخ‌های HTTPS با هدر طولانی (حدود ۵ کیلوبایت به بالا) گیر می‌کند (روی یک سرور بی‌طرف هم، با تونل و بی تونل، بازتولید شد) و ریدایرکت‌های `github.com` چنین هدری دارند. حالا بسته و `SHA256SUMS` از API خود GitHub (`api.github.com/.../releases/assets/<id>` با `Accept: application/octet-stream`) دانلود می‌شود که پاسخ‌هایش کوتاه است؛ آدرس قبلی به‌عنوان جایگزین می‌ماند. بررسی چک‌سام تغییری نکرده است.
- همین اصلاح جاهای دیگر هم اعمال شد: منبع `github` برای xray-core (`fetch`) و `install.sh` (دانلود بسته) اول از API می‌گیرند و بعد آدرس قدیمی؛ هر سه اگر روتر `curl` یا `wget` GNU داشته باشد آن را هم امتحان می‌کنند (`/usr/lib/xguard/ghlib.sh`). `install.sh` را می‌شود مستقیم از `raw.githubusercontent.com/.../main/tools/install.sh` اجرا کرد (خودش آخرین Release را پیدا می‌کند) و دستور نصب در مستندات از همین آدرس استفاده می‌کند.

## 3.0.4 — exempted domains with router_mode vpn / دامنه‌های مستثنا با router_mode vpn

**EN**
- **Fix:** with `router_mode vpn` the exempted ("whitelist") domains did not open at all on an SSH node. dnsmasq asks the direct DNS server (`dns_bypass`, else the WAN's own resolver) for those names, but the router's own UDP, including that query, was sent into the tunnel, and an SSH tunnel has no UDP: the names never resolved (`Operation not permitted` / timeouts). With other node types the query went through the tunnel instead of out directly, so the answer was the VPN exit's view. The router's own TCP/UDP port 53 to that DNS server is now skipped by the router rules. Test added.

**FA**
- **رفع اشکال:** با `router_mode vpn` دامنه‌های مستثنا («لیست سفید») روی نود SSH اصلاً باز نمی‌شدند. dnsmasq نام این دامنه‌ها را از DNS مستقیم (`dns_bypass`، وگرنه DNS خود WAN) می‌پرسد، ولی ترافیک UDP خود روتر، از جمله همین پرسش، وارد تونل می‌شد و تونل SSH اصلاً UDP ندارد: نام‌ها هرگز resolve نمی‌شدند (`Operation not permitted` یا timeout). با نودهای دیگر پرسش به‌جای مستقیم از تونل می‌گذشت و جواب همان دید خروجی VPN بود. حالا پورت 53 (TCP و UDP) روتر به آن DNS در قانون‌های روتر رد می‌شود. آزمون اضافه شد.

## 3.0.3 — SSH key in the web UI / کلید SSH در صفحهٔ وب

**EN**
- **Nodes → SSH key:** shows the key xguard uses for SSH nodes and `ssh://` sources (type, fingerprint, public key to copy into the server's `authorized_keys`), creates a new ed25519 key, or stores a private key you paste or upload (no passphrase). The private key never leaves the router. Replacing an existing key asks first. Methods: `ssh_key`, `ssh_key_generate`, `ssh_key_import`.
- An SSH node that has a **password** always logs in with the password; leave the password empty to use the key (the usual reason for `Permission denied (publickey)`: the server only allows keys and the node still had a password).

**FA**
- **نودها ← کلید SSH:** کلیدی را که xguard برای نودهای SSH و منابع `ssh://` استفاده می‌کند نشان می‌دهد (نوع، اثر انگشت، کلید عمومی برای افزودن به `authorized_keys` سرور)، کلید ed25519 جدید می‌سازد یا کلید خصوصی چسبانده‌شده/بارگذاری‌شده (بدون passphrase) را ذخیره می‌کند. کلید خصوصی هرگز از روتر بیرون نمی‌رود. جایگزینی کلید موجود تأیید می‌خواهد.
- نود SSH که **رمز** دارد همیشه با رمز وارد می‌شود؛ برای استفاده از کلید رمز را خالی بگذارید (دلیل معمول `Permission denied (publickey)`: سرور فقط کلید می‌پذیرد و نود هنوز رمز داشت).

## 3.0.2 — version and self-update in the web UI, SSH client included / نسخه و به‌روزرسانی در صفحهٔ وب، کلاینت SSH همراه بسته

**EN**
- **Version shown** in the page header and in *Settings → Version & update*.
- **Self-update from the web UI:** *Check for updates* asks GitHub for the latest release (through the router, so it works through the VPN too); *Update from GitHub* downloads the package for this router (`.ipk` or `.apk`), verifies it against the release's `SHA256SUMS`, and installs it with opkg/apk; *Update from a file* uploads an `xguard_*.ipk` / `xguard-*.apk` you downloaded on a PC (for routers that cannot reach GitHub). Settings are kept. The installation runs in its own session, because the package restarts rpcd and ends the web session; the page asks for the password again and reloads. Only newer versions are installed; the helper is `/usr/libexec/xguard/update` (`update check`, `update run github|file`); `option update_repo` changes the repository.
- `openssh-client`, `openssh-keygen` and `sshpass` are now dependencies of the package (opkg and apk). Before, they came only with `install.sh --with-ssh`, so an SSH-tunnel node never started on a normal install: OpenWrt's own `ssh` is dropbear's `dbclient`, which has no `-D`. The log said `OpenSSH is not installed` and xguard kept failing over between nodes.
- Upgrading from 3.0.x with `opkg install xguard_3.0.2-1_all.ipk` / `apk add` installs them. `install.sh --with-ssh` is still accepted but does nothing. Cost: about 2 MB to download, 1-5 MB installed (less when OpenSSL is already on the router).
- `install.sh` warns at the end when the SSH client is missing; docs (INSTALL, TROUBLESHOOTING, README) updated.

**FA**
- **نمایش نسخه** در بالای صفحه و در *تنظیمات ← نسخه و به‌روزرسانی*.
- **به‌روزرسانی از صفحهٔ وب:** *بررسی نسخهٔ جدید* آخرین Release را از GitHub می‌پرسد (از طریق خود روتر، پس از VPN هم کار می‌کند)؛ *به‌روزرسانی از GitHub* بستهٔ این روتر (`.ipk` یا `.apk`) را دانلود، با `SHA256SUMS` همان Release راستی‌آزمایی و با opkg/apk نصب می‌کند؛ *به‌روزرسانی از فایل* بستهٔ `xguard_*.ipk` / `xguard-*.apk` را که روی کامپیوتر دانلود کرده‌اید بارگذاری می‌کند (برای روترهایی که به GitHub نمی‌رسند). تنظیمات حفظ می‌شود. نصب در نشست جداگانه‌ای اجرا می‌شود چون بسته rpcd را ری‌استارت می‌کند و نشست وب را می‌بندد؛ صفحه دوباره رمز می‌خواهد و خودش بارگذاری می‌شود. فقط نسخهٔ جدیدتر نصب می‌شود؛ ابزار `/usr/libexec/xguard/update` است (`update check`، `update run github|file`) و `option update_repo` مخزن را عوض می‌کند.
- `openssh-client`، `openssh-keygen` و `sshpass` حالا وابستگی بسته‌اند (opkg و apk). قبلاً فقط با `install.sh --with-ssh` می‌آمدند، برای همین در نصب معمولی نود تونل SSH هرگز راه نمی‌افتاد: `ssh` خود OpenWrt همان `dbclient` دراپبر است که `-D` ندارد. لاگ می‌گفت `OpenSSH is not installed` و xguard مدام بین نودها جابه‌جا می‌شد.
- ارتقا از 3.0.x با `opkg install xguard_3.0.2-1_all.ipk` / `apk add` آن‌ها را نصب می‌کند. `install.sh --with-ssh` هنوز پذیرفته می‌شود ولی کاری نمی‌کند. هزینه: حدود ۲ مگابایت دانلود، ۱ تا ۵ مگابایت نصب‌شده (اگر OpenSSL از قبل روی روتر باشد کمتر).
- `install.sh` در پایان اگر کلاینت SSH نباشد هشدار می‌دهد؛ مستندات (INSTALL، TROUBLESHOOTING، README) به‌روز شد.

## 3.0.1 — the router's own traffic through the VPN / ترافیک خود روتر از VPN

**EN**
- **`router_mode`:** `option router_mode 'vpn'` (Network tab, card *Router's own traffic*) sends the router's own traffic (opkg, NTP, wget, ...) through xray like a VPN device. TCP is redirected in the nat output hook; UDP is marked in a route-type output chain and picked up by TPROXY on `lo`. It fails closed while xray is down. Default `direct` = unchanged behaviour.
- xray's own sockets now carry `SO_MARK 0xff`, which the new rules skip, so xray never loops into itself. Not proxied: loopback/LAN destinations, the bypass list. SSH nodes need an IP address as `host` in this mode.
- Verified on a real router (OpenWrt 24.10, mipsel): public IP from the router is the VPN exit, large HTTPS downloads work, the conntrack entry shows the redirect.

**FA**
- **`router_mode`:** با `option router_mode 'vpn'` (تب شبکه، کارت *ترافیک خود روتر*) ترافیک خود روتر (opkg، NTP، wget، ...) مثل یک دستگاه VPN از xray می‌گذرد. TCP در hook خروجی nat هدایت می‌شود؛ UDP در یک زنجیرهٔ route علامت می‌خورد و TPROXY روی `lo` آن را می‌گیرد. تا وقتی xray خاموش است، اینترنت روتر هم بسته است (fail-closed). پیش‌فرض `direct` یعنی رفتار قبلی.
- سوکت‌های خود xray حالا `SO_MARK 0xff` دارند و قانون‌های جدید آن‌ها را رد می‌کنند، پس xray به خودش برنمی‌گردد. هدایت نمی‌شوند: مقصد loopback/LAN و لیست bypass. در این حالت `host` نود SSH باید IP باشد.
- روی روتر واقعی (OpenWrt 24.10، mipsel) تأیید شد: IP عمومی روتر همان خروجی VPN است، دانلود بزرگ HTTPS کار می‌کند و conntrack هدایت را نشان می‌دهد.

## 3.0.0 — new web UI in Persian and English / صفحهٔ وب جدید، فارسی و انگلیسی

Includes 2.0.1 below (2.0.1 was never released on its own). / شامل 2.0.1 پایین هم هست (2.0.1 جداگانه منتشر نشد).

**EN**
- **Two languages:** the web UI is in Persian and English; the `FA / EN` button switches it (also on the login screen) and the page turns right-to-left or left-to-right with it. Dates follow the language (Solar Hijri / Gregorian). The choice is remembered in the browser; Persian stays the default.
- **New look:** sidebar navigation with icons (a bottom bar on phones), light and dark theme (follows the system until you pick one), grouped status panels, clearer tables, buttons and messages.
- **The Status tab draws the route traffic takes:** devices → kill-switch → xray → node. Green and moving when the tunnel is up; when it is down the line breaks after the kill-switch, which shows that the direct route stays closed. The node in use is marked in the Nodes list.
- **Vazirmatn font** shipped with the page (46 KB, Persian + Latin subset, SIL OFL), no CDN: the page works without internet.
- The package grows from ~75 KB to ~130 KB (installed: ~225 KB to ~300 KB).

**FA**
- **دو زبانه:** صفحهٔ وب فارسی و انگلیسی است؛ دکمهٔ `FA / EN` (در صفحهٔ ورود هم) زبان را عوض می‌کند و جهت صفحه هم همراهش راست‌به‌چپ یا چپ‌به‌راست می‌شود. تاریخ هم با زبان عوض می‌شود (شمسی / میلادی). انتخاب در مرورگر می‌ماند؛ پیش‌فرض فارسی است.
- **ظاهر جدید:** منوی کناری با آیکون (در موبایل نوار پایین صفحه)، حالت روشن و تاریک (تا وقتی انتخاب نکنید از تنظیم سیستم پیروی می‌کند)، پنل‌های وضعیت گروه‌بندی‌شده، جدول‌ها، دکمه‌ها و پیام‌های خواناتر.
- **تب وضعیت مسیر ترافیک را نشان می‌دهد:** دستگاه‌ها ← kill-switch ← xray ← نود. وقتی تونل وصل است سبز و در حرکت است؛ وقتی قطع است خط بعد از kill-switch قطع می‌شود، یعنی راه مستقیم بسته مانده. نود در حال استفاده در لیست نودها علامت دارد.
- **فونت وزیرمتن** همراه صفحه (۴۶ کیلوبایت، فقط حروف فارسی و لاتین، مجوز SIL OFL)، بدون CDN: صفحه بدون اینترنت هم کار می‌کند.
- حجم بسته از حدود ۷۵ به حدود ۱۳۰ کیلوبایت می‌رسد (پس از نصب: از حدود ۲۲۵ به حدود ۳۰۰ کیلوبایت).

## 2.0.1 — light install: small package, xray as a separate download / نصب کم‌حجم: بستهٔ کوچک، xray دانلود جدا

**EN**
- The package is ~80 KB and identical for every CPU. xray (10-13 MB) is a separate download per CPU (`xray-<arch>.gz`) and, by default, lives in RAM, never on flash. The release no longer contains per-CPU bundles (they were 10-13 MB each; 2.0.0 shipped them).
- The SSH client (OpenSSH + OpenSSL, ~5 MB installed, only needed by SSH-tunnel nodes) is no longer a dependency: `install.sh --with-ssh`. A SSH node without real OpenSSH (OpenWrt's own `ssh` is dropbear, which has no `-D`) now logs a clear message instead of reconnecting forever.
- About 1.6 MB of flash for xguard and its dependencies, +1.4 MB for `dnsmasq-full` (skippable with `install.sh --keep-dnsmasq`).
- `install.sh` re-run with the same version installs only the dependencies that are missing (installing already-installed ones upgraded `ucode` without its library and broke LuCI).

**FA**
- بسته حدود ۸۰ کیلوبایت و برای همهٔ CPUها یکی است. xray (۱۰ تا ۱۳ مگابایت) برای هر CPU دانلود جداست (`xray-<arch>.gz`) و به‌طور پیش‌فرض در RAM است، نه روی فلش. Release دیگر بستهٔ هر CPU را ندارد (هرکدام ۱۰ تا ۱۳ مگابایت بود؛ نسخهٔ 2.0.0 آن‌ها را داشت).
- کلاینت SSH (OpenSSH + OpenSSL، حدود ۵ مگابایت، فقط برای نودهای SSH) دیگر وابستگی نیست: `install.sh --with-ssh`. نود SSH بدون OpenSSH واقعی (دستور `ssh` خود OpenWrt همان dropbear است و `-D` ندارد) حالا پیام روشن در لاگ می‌دهد، نه اتصال مجدد بی‌پایان.
- حدود ۱٫۶ مگابایت فلش برای xguard و وابستگی‌هایش، و ۱٫۴ مگابایت بیشتر برای `dnsmasq-full` (با `install.sh --keep-dnsmasq` رد می‌شود).
- اجرای دوبارهٔ `install.sh` با همان نسخه فقط وابستگی‌های نصب‌نشده را نصب می‌کند (نصب مجدد وابستگی‌های موجود `ucode` را بدون کتابخانه‌اش به‌روز می‌کرد و LuCI را خراب می‌کرد).

## 2.0.0 — any router, OpenWrt 22.03+, xray on RAM or flash, per-user blocking / هر روتر، OpenWrt 22.03 به بعد، xray در RAM یا فلش، مسدودسازی هر کاربر

**EN**
- **Package only, no firmware image any more.** xguard installs on an existing OpenWrt and pulls in its dependencies from the router's own feeds: `.ipk` (opkg, OpenWrt 22.03 / 23.05 / 24.10), `.apk` (apk, 25.12+), and `install.sh`, which picks the right one, swaps `dnsmasq` for `dnsmasq-full` (keeping `/etc/config/dhcp`) and downloads xray.
- **Any router / CPU.** The package is architecture independent; xray-core is downloaded for the router's CPU (`xguardctl arch`: arm64-v8a, mips32le, arm32-v7a, …). Verified on a Xiaomi AX3000T (aarch64).
- **OpenWrt 22.03+**: fixed for ucode 2022 (config sections were silently not read: `cursor.foreach()` needs an explicit `load()`; no `slice()` builtin). 21.02 and older cannot be supported (no ucode, no firewall4).
- **Where xray lives** (`xray_storage`): `ram` (default), `flash` (`/usr/share/xguard/xray`: survives reboots, frees ~30 MB of RAM; falls back to RAM when flash is full) or `system` (an existing binary such as the `xray-core` package). Switching moves the binary and restarts xray once.
- **New xray sources**: `github` (official release for this CPU, verified against the `.dgst`), `feed` (the `xray-core` package of the router's feeds, binary only — for networks where GitHub is blocked), and `{arch}` in mirror URLs (`xray-{arch}.gz`). Default: `github`, `feed`. Downloads work while the tunnel is down: only the download domains are resolved through the WAN resolvers (dnsmasq servers file) for the duration of the download.
- **Per-user blacklist** (`config ublock`, tab *Blocking*): sites / IPs / CIDRs blocked for one device only. Enforced in prerouting with nft sets filled by dnsmasq-full's nftset (and from the DNS log), plus xray `source`+`domain` rules for tunnelled traffic. The usage report offers *block for everybody* or *only this device*.
- **WAN interfaces detected** from the firewall's masquerading zone (WAN port, PPPoE, Wi‑Fi client uplink, …) when `wan_if` is not set; re-checked while running.
- **Memory limits sized from RAM** when `mem_limit` / `rss_kill` are not set (128 MB: 28/46, 256 MB: 64/110, …); conntrack and zram adapted to the router; `GOMAXPROCS` = CPU count.
- Generated xray configs use the classic `vnext` / `servers` outbound form, so older xray binaries (feed / system) work too.
- Stopping xguard no longer kills other xray processes (e.g. of the `xray-core` package).
- Tools: `build-xray.{sh,ps1}` per CPU, `push-xray.ps1 -Arch auto`, multi-arch mirror helpers; CI runs all test suites on OpenWrt 22.03, 23.05, 24.10 and 25.12; new `tests/test-features.sh`.

**FA**
- **فقط بسته، دیگر ایمیج فریمور نیست.** xguard روی OpenWrt موجود نصب می‌شود و وابستگی‌هایش را از مخزن خود روتر نصب می‌کند: `.ipk` (opkg، OpenWrt 22.03 / 23.05 / 24.10)، `.apk` (apk، 25.12 به بعد)، و `install.sh` که بستهٔ درست را انتخاب می‌کند، `dnsmasq` را با `dnsmasq-full` عوض می‌کند (`/etc/config/dhcp` حفظ می‌شود) و xray را دانلود می‌کند.
- **هر روتر / هر CPU.** بسته مستقل از معماری است؛ xray-core برای CPU روتر دانلود می‌شود (`xguardctl arch`: arm64-v8a، mips32le، arm32-v7a، …). روی Xiaomi AX3000T (aarch64) تأیید شده.
- **OpenWrt 22.03 به بعد:** رفع مشکل ucode نسخهٔ 2022 (بخش‌های کانفیگ بی‌صدا خوانده نمی‌شدند: `cursor.foreach()` به `load()` صریح نیاز دارد؛ تابع `slice()` وجود ندارد). 21.02 و قدیمی‌تر قابل پشتیبانی نیستند (ucode و firewall4 ندارند).
- **محل نگهداری xray** (`xray_storage`): `ram` (پیش‌فرض)، `flash` (`/usr/share/xguard/xray`: بعد از ریبوت می‌ماند، حدود ۳۰ مگابایت RAM آزاد می‌کند؛ اگر فلش پر باشد به RAM برمی‌گردد) یا `system` (باینری موجود مثل بستهٔ `xray-core`). با تغییر، باینری منتقل و xray یک بار ری‌استارت می‌شود.
- **منابع جدید xray:** `github` (نسخهٔ رسمی برای این CPU، بررسی‌شده با `.dgst`)، `feed` (بستهٔ `xray-core` از مخزن روتر، فقط باینری — برای شبکه‌هایی که GitHub بسته است)، و `{arch}` در آدرس mirror (`xray-{arch}.gz`). پیش‌فرض: `github`، `feed`. دانلود وقتی تونل قطع است هم کار می‌کند: فقط دامنه‌های دانلود، فقط در مدت دانلود، از DNS خود WAN resolve می‌شوند (فایل servers در dnsmasq).
- **لیست سیاه هر کاربر** (`config ublock`، تب *مسدودسازی*): سایت / IP / CIDR فقط برای یک دستگاه بسته می‌شود. در prerouting با مجموعه‌های nft که nftset در dnsmasq-full (و لاگ DNS) پرشان می‌کند، به‌علاوهٔ قانون `source`+`domain` در xray برای ترافیک تونل. گزارش مصرف دکمهٔ *مسدود برای همه* یا *فقط این دستگاه* دارد.
- **تشخیص خودکار اینترفیس‌های WAN** از zone دارای masquerade در فایروال (پورت WAN، PPPoE، اتصال Wi‑Fi کلاینت، …) وقتی `wan_if` تنظیم نشده؛ در حین کار هم دوباره بررسی می‌شود.
- **سقف حافظه بر اساس RAM** وقتی `mem_limit` / `rss_kill` تنظیم نشده (۱۲۸ مگابایت: ۲۸/۴۶، ۲۵۶ مگابایت: ۶۴/۱۱۰، …)؛ conntrack و zram متناسب با روتر؛ `GOMAXPROCS` = تعداد هسته‌ها.
- کانفیگ تولیدشدهٔ xray از شکل کلاسیک `vnext` / `servers` استفاده می‌کند تا نسخه‌های قدیمی‌تر xray (مخزن / سیستم) هم کار کنند.
- توقف xguard دیگر پروسه‌های xray دیگر (مثلاً بستهٔ `xray-core`) را نمی‌کشد.
- ابزارها: `build-xray.{sh,ps1}` برای هر CPU، `push-xray.ps1 -Arch auto`، ابزار mirror چندمعماری؛ CI همهٔ آزمون‌ها را روی OpenWrt 22.03، 23.05، 24.10 و 25.12 اجرا می‌کند؛ آزمون جدید `tests/test-features.sh`.

## 1.2.0 — default allowance, exempted domains actually exempted / سقف پیش‌فرض و رفع استثنای دامنه‌ای

**EN**
- New **blacklist** (`config block`, tab *Network and devices*): domains / IPv4 / CIDR nobody may reach; ready-made lists for background updates; **block** button in the usage report.
- Usage report keeps **full host names** (random per-connection labels collapsed to `*.site`), shown two-level: app or site, then hosts. Windows / Apple / Google Play / Xiaomi updates are grouped separately.
- Fix (important, present since 0.1.0): addresses of exempted **domains** never reached the nft set `bypass_dyn`: xguard wrote an option OpenWrt's dnsmasq ignores. Those sites therefore still went through xray, were counted as **VPN**, were slowed when the VPN allowance ran out, and stopped working when the tunnel was down. It now uses a `config ipset` section (`dhcp.xguard_bypass`).
- Also: cached DNS answers of exempted domains are added from the query log, addresses stay while in use and survive ruleset reloads; removing a domain flushes the set.
- Fix: raising the allowance of a throttled user did not free them.
- New **default allowance** (`def_wl_mb`, `def_wl_kbps`, `def_vpn_mb`, `def_vpn_kbps`): per-device daily quota for everybody without an own quota who is not excepted from `default_mode`. In `direct` mode it is the whitelist allowance only; in `vpn` mode both.
- Fix: with an empty `dhcp.leases` (after a reboot) MAC-based quotas found no address; the ARP table is used as well.

**FA**
- **لیست سیاه** جدید (`config block`، تب *شبکه و دستگاه‌ها*): دامنه / IPv4 / CIDR که هیچ‌کس به آن‌ها نمی‌رسد؛ لیست آماده برای به‌روزرسانی‌های پس‌زمینه؛ دکمهٔ **مسدود** در گزارش مصرف.
- گزارش مصرف **نام کامل میزبان‌ها** را نگه می‌دارد (برچسب‌های تصادفی هر اتصال به `*.site` جمع می‌شود) و دو سطحی نشان می‌دهد: برنامه یا سایت، بعد میزبان‌ها. آپدیت‌های ویندوز / اپل / Google Play / شیائومی جدا گروه می‌شوند.
- رفع باگ (مهم، از 0.1.0): آدرس **دامنه‌های** استثنا هرگز به مجموعهٔ `bypass_dyn` نمی‌رسید چون xguard گزینه‌ای می‌نوشت که dnsmasq در OpenWrt نادیده می‌گیرد. پس آن سایت‌ها همچنان از xray رد می‌شدند، **VPN** شمرده می‌شدند، با تمام شدن سقف VPN کند می‌شدند و با قطع تونل از کار می‌افتادند. حالا از بخش `config ipset` (`dhcp.xguard_bypass`) استفاده می‌شود.
- همچنین پاسخ‌های کش‌شدهٔ DNS دامنه‌های استثنا از لاگ پرسمان اضافه می‌شوند، آدرس‌ها تا وقتی استفاده می‌شوند می‌مانند و با بارگذاری مجدد قواعد پاک نمی‌شوند؛ حذف دامنه مجموعه را خالی می‌کند.
- رفع باگ: بالا بردن سقف کاربرِ محدودشده او را آزاد نمی‌کرد.
- **سقف پیش‌فرض** جدید (`def_wl_mb`، `def_wl_kbps`، `def_vpn_mb`، `def_vpn_kbps`): سهمیهٔ روزانهٔ هر دستگاه برای همهٔ کسانی که سهمیهٔ جدا ندارند و از `default_mode` استثنا نشده‌اند. در حالت `direct` فقط سقف لیست سفید، در حالت `vpn` هر دو.
- رفع باگ: با خالی بودن `dhcp.leases` (بعد از ریستارت) سهمیه‌های مبتنی بر MAC آدرسی پیدا نمی‌کردند؛ حالا جدول ARP هم استفاده می‌شود.

## 1.1.1 — shutdown flush fix / رفع ذخیره‌نشدن آمار هنگام ریستارت

**EN**
- Fix: usage was not written to flash at reboot (only every `acct_save` seconds), so a reboot lost up to 10 minutes of numbers. Cause: the init script stopped at `STOP=99`, which procd runs after `K90umount` (file systems already unmounted). It now stops at `STOP=05` and flushes synchronously; the upgrade removes the stale `K99xguard` link. Verified on a real reboot (flush at shutdown, flash file updated).
- Verified on hardware: xray is fetched automatically after every boot from an `ssh://` mirror (`list source 'ssh://xguard-mirror@HOST/xray.gz'`, forced-command key, `tools/mirror/setup-mirror.sh`) in about 25 s.

**FA**
- رفع باگ: آمار هنگام ریستارت روی فلش نوشته نمی‌شد (فقط هر `acct_save` ثانیه)، پس ریستارت تا ۱۰ دقیقه از اعداد را از بین می‌برد. علت: اسکریپت init با `STOP=99` متوقف می‌شد که procd بعد از `K90umount` (فایل‌سیستم‌ها قبلاً unmount شده‌اند) اجرا می‌کند. حالا با `STOP=05` و ذخیرهٔ همگام متوقف می‌شود؛ ارتقا لینک قدیمی `K99xguard` را پاک می‌کند. روی ریستارت واقعی تأیید شد.
- روی سخت‌افزار تأیید شد: xray بعد از هر بوت خودکار از میرور `ssh://` (کلید با forced-command، `tools/mirror/setup-mirror.sh`) در حدود ۲۵ ثانیه گرفته می‌شود.

## 1.1.0 — usage report and daily quotas / گزارش مصرف و سهمیهٔ روزانه

**EN**
- **Usage report** (web UI tab *Usage*, `xguardctl usage`): per client IP, bytes in two classes — *whitelist* (traffic that does not enter the tunnel) and *VPN* — and per site / app. Sites are named from dnsmasq's query log (RAM only); the web UI groups them into apps.
- **Daily quotas** (`config quota`, tab *Limits and quotas*): every user gets two separate allowances (whitelist and VPN). When one is used up, only that class is slowed down to a speed you choose (or cut off with `0`). Enforced in the kernel with nftables `quota` + `limit` objects. Resets daily at `reset_time` (default 00:00, Tehran time via `tz_offset`), manual reset per user.
- Usage is written to flash (gzip, a few KB per day, every `acct_save` = 600 s and at shutdown) and re-seeded into the ruleset at boot, so a **reboot does not lose the numbers**. A clock that is behind the last saved time never starts a new day (no RTC).
- New `xguardacct` procd instance does the periodic harvest, separate from the supervisor so it can never stall the kill-switch. New `acctlib.uc` / `acct.uc`; the ruleset gains the sets `pair_w/pair_v/cli_w/cli_v`, the chains `acct_fwd/acct_in/acct_out` and a conntrack mark on VPN connections.
- `xguardd` enables dnsmasq's `logqueries` (log in `/tmp/xguard/dns.log`, ≤ 256 KB) while accounting is on and restores your own settings when it is off.
- Tests: `tests/test-acct.sh` (31 checks: parsers, deltas, persistence, rollover, retention, reset); also verified live on a Xiaomi 4A with real traffic in an isolated copy of the ruleset (per-site counting through REDIRECT, whitelist counting, throttle to the configured speed).
- Known: IPv4 only; firewall flow offloading must stay off; accounting runs only while xguard is enabled.

**FA**
- **گزارش مصرف** (تب *مصرف* در صفحهٔ وب، `xguardctl usage`): برای هر IP بایت‌ها در دو دسته — *لیست سفید* (ترافیکی که وارد تونل نمی‌شود) و *VPN* — و به‌تفکیک سایت / برنامه. نام سایت‌ها از لاگ پرسمان dnsmasq (فقط RAM) می‌آید و صفحهٔ وب آن‌ها را در برنامه‌ها گروه می‌کند.
- **سهمیهٔ روزانه** (`config quota`، تب *محدودیت و سهمیه*): هر کاربر دو سقف جدا دارد (لیست سفید و VPN). وقتی یکی تمام شود فقط سرعت همان بخش به عددی که تعیین کرده‌اید کم می‌شود (یا با `0` قطع). اعمال آن در کرنل با اشیای `quota` و `limit` در nftables است. هر روز در `reset_time` ریست می‌شود (پیش‌فرض ۰۰:۰۰ به وقت تهران با `tz_offset`) و ریست دستی برای هر کاربر هست.
- مصرف روی فلش نوشته می‌شود (gzip، چند کیلوبایت در روز، هر `acct_save` = ۶۰۰ ثانیه و هنگام خاموشی) و هنگام بوت دوباره داخل ruleset ریخته می‌شود؛ پس **ریستارت روتر آمار را پاک نمی‌کند**. ساعتی که از آخرین زمان ذخیره عقب‌تر باشد هرگز روز جدید شروع نمی‌کند (RTC نداریم).
- یک instance جدید procd به نام `xguardacct` خواندن دوره‌ای را انجام می‌دهد؛ جدا از ناظر است تا هرگز kill-switch را متوقف نکند. فایل‌های جدید `acctlib.uc` / `acct.uc`؛ ruleset مجموعه‌های `pair_w/pair_v/cli_w/cli_v`، زنجیره‌های `acct_fwd/acct_in/acct_out` و یک mark در conntrack برای اتصال‌های VPN می‌گیرد.
- `xguardd` تا وقتی شمارش روشن است `logqueries` در dnsmasq را روشن می‌کند (لاگ در `/tmp/xguard/dns.log`، حداکثر ۲۵۶ کیلوبایت) و با خاموش شدن، تنظیمات خودتان را برمی‌گرداند.
- تست‌ها: `tests/test-acct.sh` (۳۱ بررسی: پارسرها، دلتا، ماندگاری، تغییر روز، نگه‌داری، ریست)؛ همچنین روی Xiaomi 4A با ترافیک واقعی در یک کپی ایزوله از ruleset سنجیده شد (شمارش هر سایت از مسیر REDIRECT، شمارش لیست سفید، کاهش سرعت تا عدد تعیین‌شده).
- محدودیت‌ها: فقط IPv4؛ flow offloading فایروال باید خاموش بماند؛ شمارش فقط وقتی xguard روشن است کار می‌کند.

## 1.0.1 — UI polish / ظاهر جدید

**EN**
- Refreshed web UI (CSS only, +3.6 KB): teal palette for light/dark, pill-style tabs, status dot (pulses when connected), toggle switch for enable, stat tiles on the Status tab, clearer focus and hover states, softer cards.

**FA**
- ظاهر جدید رابط وب (فقط CSS، حدود ۳٫۶ کیلوبایت بیشتر): پالت تیل برای حالت روشن و تیره، تب‌های قرصی، نقطهٔ وضعیت (هنگام اتصال پالس می‌زند)، کلید فعال‌سازی، کاشی‌های آمار در تب وضعیت، فوکوس و hover واضح‌تر و کارت‌های نرم‌تر.

## 1.0.0 — stable / پایدار

First stable release (the 0.1.0-rc* entries below were the pre-releases). / اولین انتشار پایدار (موارد 0.1.0-rc* پایین‌تر پیش‌انتشار بودند).

**EN**
- `dnsmasq-full` is now a mandatory dependency of the ipk and part of the image (needed for `nftset`).
- Exempt domains: dnsmasq gets a direct upstream per domain (works with stock dnsmasq) and, with `dnsmasq-full` (nftset), the resolved IPs are added to the nft set `bypass_dyn`, which the kill-switch skips, so the domains work even with xray down.
- Fix (important): when the node address is a host name, xray resolved it through the router's resolver, which forwards to xray itself, so the tunnel could never come up once xguard was enabled ("node is dead"). xray now resolves the node's name itself via the bootstrap DNS, outside the tunnel.
- Exempt (bypass) domains are now resolved outside the tunnel by default (the WAN's upstream resolver, else bootstrap DNS). A single dead node no longer restarts xray every 30 s (which also cut the exempt domains): xray keeps running and keeps probing.
- UI: the per-device mode selector was removed (a special device is always the opposite of the default policy).
- New global policy `default_mode` (`direct` | `vpn`): either everybody is direct and only chosen interfaces/devices use the VPN, or everybody uses the VPN (fail-closed) and only chosen ones are exempt. Also covers devices that are not listed anywhere. Interface mode `direct` now works in `vpn` policy.
- Web UI: nodes are edited in a sectioned form (connection, transport, security, advanced: fingerprint, fragment, mux, MTU, ALPN, REALITY keys, ...) with drop-downs; raw JSON only for protocols without a form.
- Fix: drop-down menus always showed their last option as selected. Warning card when no interface is set to VPN.
- Fix: `push-xray` raced with the supervisor's retry sleep, which then deleted the freshly pushed binary. The supervisor now wakes for operator commands.
- Fix: the xray version shown is read from the binary (was stale while idle).
- Mirror helpers for HTTPS with a pinned self-signed certificate (`tools/mirror/setup-https-mirror.sh`, `/etc/xguard/pin/<host>.crt`).

**FA**
- `dnsmasq-full` حالا وابستگی اجباری ipk و بخشی از ایمیج است (برای `nftset` لازم است).
- دامنه‌های استثنا: dnsmasq برای هر دامنه upstream مستقیم می‌گیرد (با dnsmasq معمولی هم کار می‌کند) و با `dnsmasq-full` (nftset) IPهای resolve‌شده در مجموعهٔ nft به نام `bypass_dyn` می‌روند که kill-switch آن را رد می‌کند؛ پس دامنه‌ها حتی با xray خاموش کار می‌کنند.
- رفع باگ (مهم): وقتی آدرس نود یک نام میزبان بود، xray آن را از resolver روتر می‌پرسید که خودش به xray می‌رفت؛ پس بعد از روشن شدن xguard تونل هرگز بالا نمی‌آمد («node is dead»). حالا xray نام نود را خودش و با DNS بوت‌استرپ، بیرون از تونل resolve می‌کند.
- دامنه‌های استثنا (bypass) حالا به‌طور پیش‌فرض بیرون از تونل resolve می‌شوند (DNS بالادست WAN، وگرنه DNS بوت‌استرپ). یک نود مرده دیگر هر ۳۰ ثانیه xray را ری‌استارت نمی‌کند (که دامنه‌های استثنا را هم قطع می‌کرد): xray روشن می‌ماند و پروب ادامه دارد.
- رابط: انتخاب «حالت» هر دستگاه حذف شد (دستگاه ویژه همیشه برعکس سیاست پیش‌فرض است).
- سیاست سراسری جدید `default_mode` (`direct` | `vpn`): یا همه مستقیم‌اند و فقط اینترفیس/دستگاه‌های انتخابی VPN می‌شوند، یا همه از VPN می‌گذرند (fail-closed) و فقط انتخابی‌ها مستثنا هستند. دستگاه‌های تعریف‌نشده را هم پوشش می‌دهد. حالت `direct` اینترفیس حالا در سیاست `vpn` کار می‌کند.
- صفحهٔ وب: نودها در فرم بخش‌بندی‌شده ویرایش می‌شوند (اتصال، انتقال، امنیت، پیشرفته: fingerprint، fragment، mux، MTU، ALPN، کلیدهای REALITY و …) با لیست کشویی؛ JSON خام فقط برای پروتکل‌های بدون فرم.
- رفع باگ: لیست‌های کشویی همیشه آخرین گزینه را انتخاب‌شده نشان می‌دادند. کارت هشدار وقتی هیچ اینترفیسی روی VPN نیست.
- رفع باگ: `push-xray` با خواب تلاش دوبارهٔ ناظر ناهم‌زمان می‌شد و ناظر باینری تازه‌فرستاده را پاک می‌کرد. حالا ناظر برای فرمان اپراتور زود بیدار می‌شود.
- رفع باگ: نسخهٔ xray از خود باینری خوانده می‌شود (در حالت بیکار کهنه بود).
- ابزار mirror برای HTTPS با گواهی self-signed پین‌شده (`tools/mirror/setup-https-mirror.sh`، `/etc/xguard/pin/<host>.crt`).

## 0.1.0-rc5

**EN**
- Bypass wildcard: `*.ir` / `.ir` = every site under that suffix (also `*.co.uk`, `*.example.ir`).
- LuCI: new menu entry **Services → xguard VPN** (embeds the xguard UI, reuses the LuCI session, no second login).

**FA**
- wildcard در bypass: `*.ir` / `.ir` یعنی همهٔ سایت‌های زیر آن پسوند (و `*.co.uk` و `*.example.ir`).
- LuCI: منوی جدید **Services ← xguard VPN** (رابط xguard را داخل خودش نشان می‌دهد، از نشست LuCI استفاده می‌کند و ورود دوباره نمی‌خواهد).

## 0.1.0-rc4

**EN**
- `config bypass` now accepts **domains** besides IPv4/CIDR: `example.ir` (with sub-domains), `full:host`, `keyword:word`. Domains become an xray `direct` routing rule (sniffing is switched on automatically); IPs/CIDRs still use nftables. New optional `dns_bypass` resolver for those domains.
- Invalid bypass entries are rejected by the web UI and logged as `config warning` instead of being silently dropped.
- Verified with `xray run -test`, a live xray run (split DNS + SNI routing on a test host) and 39 supervisor-simulation checks.

**FA**
- `config bypass` علاوه بر IPv4/CIDR حالا **دامنه** هم می‌پذیرد: `example.ir` (با زیردامنه‌ها)، `full:host` و `keyword:word`. دامنه‌ها به قانون مسیریابی `direct` در xray تبدیل می‌شوند (sniffing خودکار روشن می‌شود)؛ IP/CIDR همچنان با nftables است. گزینهٔ اختیاری جدید `dns_bypass` برای resolve این دامنه‌ها.
- ورودی نامعتبر bypass حالا در صفحهٔ وب رد می‌شود و در لاگ با `config warning` ثبت می‌شود؛ دیگر بی‌صدا حذف نمی‌شود.
- با `xray run -test`، اجرای واقعی xray (DNS جداگانه + مسیریابی SNI روی یک میزبان آزمایشی) و ۳۹ بررسی شبیه‌ساز ناظر تأیید شد.

## 0.1.0 — first public pre-release / اولین پیش‌انتشار

**EN**
- Kill-switch (fail-closed) per interface (`vpn` / `direct` / `block`), per-device exceptions, user bypass list.
- xray-core (official `xray_softfloat`, v26.11.9) running only from RAM; downloaded/pushed into tmpfs and verified by SHA-256; direct bootstrap DNS so the first download works while the tunnel is down.
- Supervisor with endless retries, node failover, memory watchdog (RSS and `MemAvailable`), clock fix from the HTTP `Date:` header.
- Share links (`vless`, `vmess`, `trojan`, `ss`, `socks`) + raw JSON outbounds/chains + SSH tunnel (`ssh -D`).
- Per-IP/MAC/interface speed limits (nftables policing), DNS through the tunnel only.
- Persian web UI (`/xguard/`), `xguardctl` CLI, rpcd API.
- `xguard_<ver>_all.ipk` for installing on an existing OpenWrt (opkg).
- OpenWrt 24.10.8 image for the Xiaomi Mi Router 4A Gigabit (no LuCI, zram swap, `kmod-nft-tproxy`, openssh-client).
- Tested: generated configs with `xray run -test`, ruleset with `nft -c`, supervisor sandbox simulation (34 checks), image with `sysupgrade -T`.
- **Not yet verified on live traffic:** throughput, multi-day RAM behaviour, kill-switch during a real outage, web UI against a live rpcd.

**FA**
- kill-switch (fail-closed) برای هر اینترفیس (`vpn` / `direct` / `block`)، استثنای هر دستگاه و لیست bypass.
- xray-core (نسخهٔ رسمی `xray_softfloat`، v26.11.9) فقط از RAM؛ داخل tmpfs دانلود/push و با SHA-256 تأیید می‌شود؛ DNS بوت‌استرپ مستقیم برای اینکه اولین دانلود با تونل قطع هم کار کند.
- ناظر با تلاش بی‌پایان، failover نودها، نگهبان حافظه (RSS و `MemAvailable`) و اصلاح ساعت از هدر `Date:` در HTTP.
- لینک‌های اشتراک (`vless`، `vmess`، `trojan`، `ss`، `socks`) + outbound/زنجیرهٔ JSON خام + SSH tunnel (`ssh -D`).
- محدودیت سرعت هر IP/MAC/اینترفیس (policing با nftables)، DNS فقط از تونل.
- صفحهٔ وب فارسی (`/xguard/`)، CLI به نام `xguardctl`، API روی rpcd.
- بستهٔ `xguard_<ver>_all.ipk` برای نصب روی OpenWrt موجود (opkg).
- ایمیج OpenWrt 24.10.8 برای Xiaomi Mi Router 4A Gigabit (بدون LuCI، zram swap، `kmod-nft-tproxy`، openssh-client).
- آزمایش‌شده: کانفیگ‌های تولیدی با `xray run -test`، ruleset با `nft -c`، شبیه‌سازی ناظر در sandbox (۳۴ بررسی)، ایمیج با `sysupgrade -T`.
- **هنوز روی ترافیک زنده تأیید نشده:** سرعت، رفتار RAM در چند روز، kill-switch در قطعی واقعی، صفحهٔ وب روی rpcd زنده.
