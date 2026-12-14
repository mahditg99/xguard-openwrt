# سند طراحی: هسته‌ی مشترک xguard برای اندروید، iOS، ویندوز و لینوکس

> وضعیت: پیش‌نویس طراحی (هنوز کدی نوشته نشده). مخاطب: توسعه‌دهنده‌ی پروژه.
> مبنا: کد فعلی `xguard-openwrt` نسخه‌ی 3.0 (حدود ۴٬۹۰۰ خط ucode/ash/JS).

## ۱. هدف و غیرهدف

**هدف**
- یک هسته‌ی واحد که «منطق xguard» را نگه دارد: پارس لینک، مدل تنظیمات، سیاست (vpn / direct / block)، تولید کانفیگ xray، نظارت (health-check، failover، backoff)، حسابداری و سهمیه.
- هر پلتفرم فقط یک **آداپتور** کوچک بنویسد که مسئول «گرفتن ترافیک» (TUN، nftables، WFP، VpnService، NetworkExtension) است.
- رفتار یکسان: یک لینک یا یک تنظیم باید در همه‌ی پلتفرم‌ها همان کانفیگ xray را بدهد.

**غیرهدف**
- جایگزین کردن بسته‌ی OpenWrt. آن بسته (ucode + nftables) پایدار و تست‌شده است و جدا می‌ماند.
- ادعای قابلیت یکسان در همه‌ی پلتفرم‌ها. iOS هاتسپات را کنترل نمی‌کند و اندروید بدون root هم نمی‌کند. هسته این تفاوت را با **capability** به UI می‌گوید، نه با پنهان کردن آن.
- پشتیبانی IPv6 در نسخه‌ی اول (مثل OpenWrt فعلی).

## ۲. نقشه‌ی کد فعلی به ماژول‌های هسته

| کد فعلی | ماژول هسته | قابل‌انتقال؟ | توضیح |
|---|---|---|---|
| `links.uc` (286 خط) | `links` | کامل | پارس `vless/vmess/trojan/ss/socks` به outbound ی xray. تابع خالص است. |
| `etc/config/xguard` (UCI) | `model` | کامل | به ساختار JSON با نسخه‌ی schema تبدیل می‌شود. |
| `core.uc`: `gen_xray`, `node_chain`, `compat_outbound`, `bypass_split`, `classify_bypass` | `xraygen` | کامل | تولید JSON کانفیگ xray از مدل. |
| `core.uc`: `gen_nft`, `gen_lockdown`, `nftset_groups`, `default_targets`, `quota_targets` | `policy` + آداپتور | **نیمه** | منطق «چه کسی چه می‌شود» در `policy` می‌ماند. متن nft در آداپتور لینوکس/OpenWrt می‌ماند. |
| `xguardd` (ash، 717 خط) | `supervisor` | کامل (بازنویسی) | probe، failover، backoff بی‌نهایت، حد حافظه، دانلود xray. |
| `acctlib.uc` (812 خط) | `acct` | **نیمه** | جمع‌زنی، روز مالی، سهمیه، گزارش قابل‌انتقال است. خواندن شمارنده (`nft list`) آداپتور است. |
| `rpcd/ucode/xguard.uc` | `api` | کامل | همان متدها، با ترنسپورت دیگر (بخش ۶). |
| `www/xguard/index.html` (1106 خط) | `ui` | بیشتر | با یک لایه‌ی ترنسپورت جایگزین ubus می‌شود. |
| `core.uc`: `mem_limits`, `wan_ifaces`, `xray_arch`, `known_clients` | آداپتور | خیر | مخصوص روتر. |

نتیجه: حدود نیمی از کد منطق خالص است و مستقیماً به هسته می‌رود. نیم دیگر («خواندن/نوشتن سیستم») همان چیزی است که آداپتورها می‌شوند.

## ۳. معماری

```
        ┌──────────────── UI ─────────────────┐
        │ Android(Compose) iOS(SwiftUI) Web/Tauri │
        └───────────────┬──────────────────────┘
                        │ api (JSON-RPC: status, get_config, save_config, ...)
        ┌───────────────▼──────────────────────┐
        │               CORE (Go)               │
        │ links  model  policy  xraygen         │
        │ supervisor    acct    api             │
        └───┬────────┬────────┬────────┬───────┘
            │Dataplane│ Clients│ Runner │ Store/Clock/Log     ← interfaceهای بخش ۵
        ┌───▼────────▼────────▼────────▼───────┐
        │  Adapter: linux | openwrt* | windows │
        │           android | ios              │
        └──────────────────────────────────────┘
        (* آداپتور openwrt همان کد فعلی ucode است؛ فقط API و golden testها مشترک‌اند)
```

زبان هسته: **Go**. دلیل‌ها: xray خودش Go است و می‌شود آن را داخل همان فرایند embed کرد؛ `gomobile bind` از هسته AAR (اندروید) و xcframework (iOS) می‌سازد؛ باینری‌ی ایستای ویندوز/لینوکس بدون وابستگی دارد؛ cross-compile ساده است.

## ۴. مدل داده

### ۴.۱ تنظیمات (`model`)
JSON با `schema_version`. معادل بخش‌های UCI فعلی:

```jsonc
{
  "schema_version": 1,
  "main":  { "enabled": true, "default_mode": "direct", "node": "n1",
             "dns_remote": "tcp://1.1.1.1", "probe_url": "...", "probe_interval": 10,
             "fail_threshold": 3, "mem_limit_mb": null },
  "nodes": [ { "id": "n1", "name": "...", "type": "link|json|ssh", "link": "...", "enabled": true } ],
  "subjects": [ ... ],     // iface / device / app  (بخش ۴.۲)
  "bypass": [ "203.0.113.0/24", "example.ir" ],
  "block":  [ "windowsupdate.com" ],
  "ublock": [ { "subject": "dev:aa:bb:..", "targets": ["instagram.com"] } ],
  "limit":  [ { "subject": "...", "down_kbps": 4000, "up_kbps": 1000 } ],
  "quota":  [ { "subject": "...", "wl_mb": 2048, "vpn_mb": 512, ... } ]
}
```
یک ابزار یک‌بار-مصرف `import-uci` فایل `/etc/config/xguard` را به این JSON تبدیل می‌کند (برای migration و تست).

### ۴.۲ Subject و Policy (قلب طراحی)
در OpenWrt «کاربر» = اینترفیس یا دستگاه (MAC/IP). در اندروید/دسکتاپ «کاربر» = **اپ/پروسه** هم هست. برای همین یک نوع عمومی:

```go
type SubjectKind string // "all" | "iface" | "device" | "app"

type Subject struct {
    Kind SubjectKind
    ID   string // iface: "phy0-ap0" | device: "mac:aa:bb.." یا "ip:192.168.5.50" | app: "com.android.chrome" / "chrome.exe"
}

type Mode string // "vpn" | "direct" | "block"

type Policy struct {
    Default   Mode                 // default_mode
    Rules     map[Subject]Mode     // iface/device/app
    Bypass    []Target             // هرگز از VPN نمی‌گذرد
    Block     []Target             // برای همه ممنوع
    UserBlock map[Subject][]Target // فقط برای یک subject ممنوع
    Limits    map[Subject]Limit
    Quotas    map[Subject]Quota
}
```

هسته **Policy را به یک Ruleset میانی (IR) کامپایل می‌کند** که مستقل از پلتفرم است:

```go
type Ruleset struct {
    XrayConfig  []byte        // خروجی xraygen (routing بر پایه‌ی domain/SNI/source که در خود xray اعمال می‌شود)
    Capture     []CaptureRule // «ترافیک چه کسی به tproxy/TUN برود»: Subject → vpn|direct|block
    Lockdown    bool          // fail-closed: اگر xray نیست subjectهای vpn هیچ اینترنتی نداشته باشند
    Limits      []LimitRule
    Quotas      []QuotaRule
    Learn       []DomainSet   // دامنه‌هایی که آداپتور باید IPشان را یاد بگیرد (برای بلاک در فایروال)
}
```
هر آداپتور `Ruleset` را به زبان خودش ترجمه می‌کند: nft، WFP، `addAllowedApplication`، `includeAllNetworks`.

### ۴.۳ Capability
آداپتور اعلام می‌کند چه کاری می‌تواند بکند و UI بر اساس آن گزینه‌ها را نشان یا پنهان می‌کند:

```go
type Capabilities struct {
    PerApp, PerDevice, PerIface bool
    KillSwitch   KillSwitchLevel // None | Advisory(راهنمایی کاربر به تنظیم سیستم) | Enforced
    DomainBlock  bool            // بلاک در لایه‌ی فایروال
    SpeedLimit, Quota bool
    Hotspot      bool            // کنترل کلاینت‌های هاتسپات
    UDP          bool
}
```

## ۵. مرز هسته و آداپتور (interfaceها)

```go
// گرفتن ترافیک و اعمال قوانین
type Dataplane interface {
    Apply(rs Ruleset) error         // idempotent؛ بدون قطع کلی ترافیک
    Lockdown() error                // قطع اضطراری subjectهای vpn (قبل از بالا آمدن xray و هنگام خرابی)
    Teardown() error
    Counters() ([]Counter, error)   // بایت به تفکیک subject و جهت
    Capabilities() Capabilities
}

// کشف دستگاه‌ها / اپ‌ها
type Clients interface {
    List() ([]Client, error)        // mac, ip, name (DHCP lease / ARP)، یا لیست اپ‌های نصب‌شده
    Watch() <-chan ClientEvent
}

// اجرای xray
type Runner interface {
    Start(cfg []byte, lim MemLimits) error  // اندروید/iOS: داخل فرایند (embed)؛ دسکتاپ: پروسه‌ی جدا یا embed
    Stop() error
    Alive() bool
    Version() string
}

// ذخیره‌سازی و محیط
type Store interface { Load() ([]byte, error); Save([]byte) error; DataDir() string }
type Clock interface { Now() time.Time }
type Logger interface { Log(level Level, msg string, kv ...any) }
type Net interface { Probe(url string, viaTunnel bool) (time.Duration, error) } // برای health-check
```

قاعده‌ها:
- هسته هیچ‌وقت `exec` یا `os/exec` یا مسیر سیستم را مستقیم صدا نمی‌زند، فقط از این interfaceها.
- آداپتور هیچ منطق «سیاست» ندارد. فقط ترجمه می‌کند.
- هر آداپتور با یک **Fake** (مثل `sim-supervisor.sh` فعلی) همراه است تا هسته بدون سخت‌افزار تست شود.

## ۶. API بین UI و هسته

همان متدهای rpcd فعلی را نگه می‌داریم تا UI وب قابل‌استفاده‌ی مجدد باشد:

`status`، `get_config`، `save_config`، `command` (start/stop/restart/switch)، `test_link`، `link_to_json`، `usage`، `usage_reset`، `usage_clear`، `logs`، `devices` + متد جدید `capabilities`.

ترنسپورت (لایه‌ی نازک، بدنه‌ی متد یکی است):

| پلتفرم | ترنسپورت |
|---|---|
| OpenWrt (فعلی) | ubus / rpcd |
| لینوکس، ویندوز (دسکتاپ) | HTTP روی `127.0.0.1` (با توکن) یا named pipe؛ UI وب در Tauri/مرورگر |
| اندروید | فراخوانی مستقیم از طریق binding gomobile (JSON string in/out) |
| iOS | همان، بین اپ و Packet Tunnel Extension با `sendProviderMessage` |

در `index.html` فقط تابعی که الان `ubus` را صدا می‌زند با `transport.call(method, params)` عوض می‌شود.

## ۷. نظارت (`supervisor`)

بازنویسی `xguardd` به Go با همان رفتار:
- چرخه‌ی حیات: `Lockdown → Apply → Runner.Start → probe` و در خرابی: backoff محدود، **تلاش بی‌نهایت**، رفتن به نود بعدی بعد از `fail_threshold` probe ناموفق.
- **fail-closed**: `Lockdown()` قبل از هر چیز و در هر خرابی. فقط وقتی `Runner.Alive()` و probe موفق است، `Apply` ترافیک را باز می‌کند.
- حد حافظه: `debug.SetMemoryLimit` برای حالت embed (اندروید/iOS)، و محدودیت RSS با watchdog برای حالت پروسه.
- دانلود xray (فقط دسکتاپ و OpenWrt): همان منبع‌ها (`github`، mirror، `sha256`) با تأیید هش. در اندروید/iOS xray داخل برنامه ارسال می‌شود، دانلود ندارد.

## ۸. حسابداری (`acct`)

- بخش خالص (در هسته): روز مالی و ریست (`day_params`, `next_reset`)، سهمیه‌ی دوگانه (whitelist / VPN)، تجمیع به تفکیک سایت، کوچک‌سازی (`fold`, `trim_sites`)، گزارش.
- بخش سیستمی (در آداپتور): خواندن شمارنده‌ها و یادگیری IP→دامنه.
  - لینوکس/OpenWrt: `nft` counters و dnsmasq log.
  - اندروید/iOS: شمارش در لایه‌ی TUN (بایت به تفکیک اتصال) و SNI از sniffing xray.
  - ویندوز: شمارنده‌ی TUN یا WFP.

## ۹. نقشه‌ی آداپتورها

| آداپتور | گرفتن ترافیک | Kill-switch | Per-subject | هاتسپات |
|---|---|---|---|---|
| `linux` | nftables TPROXY/REDIRECT (نزدیک‌ترین به OpenWrt) | قانون drop قبل از xray | device، iface، app (cgroup/skuid) | با hostapd/NM؛ per-MAC |
| `windows` | Wintun + tun2socks/xray، قوانین WFP | قوانین WFP (block) | app (مسیر exe) | ICS/WinDivert (سخت، فاز آخر) |
| `android` | `VpnService` + TUN → xray embed | Always-on + Block (راهنمایی کاربر) | app | فقط با root: iptables/TPROXY روی `ap0` |
| `ios` | `NEPacketTunnelProvider` | `includeAllNetworks=true` | ندارد | ندارد |

## ۱۰. انتخاب هسته‌ی پروکسی: xray یا sing-box

| معیار | xray (+tun2socks) | sing-box |
|---|---|---|
| سازگاری با لینک‌ها و JSON فعلی | کامل | نیاز به تبدیل؛ JSON خام xray را نمی‌پذیرد |
| TUN داخلی | ندارد (tun2socks جدا) | دارد |
| کتابخانه‌ی موبایل | libXray و مشابه (جامعه) | `libbox` رسمی |
| قوانین per-app | باید در لایه‌ی TUN انجام شود | `package_name` / `process_name` |
| لایسنس | MPL-2.0 | GPL-3.0 (با شرط اضافه) |

**پیشنهاد:** شروع با xray چون کل سرمایه‌ی فعلی (لینک‌ها، JSON، XHTTP، mKCP، SSH chain) روی آن است. لایه‌ی `Runner` طوری نوشته می‌شود که بعداً بشود sing-box را هم پشت همان interface گذاشت. قبل از تصمیم نهایی لایسنس هر دو را با لایسنس پروژه (MIT) تطبیق دهید.

## ۱۱. تست

۱. **Golden vectors:** خروجی ucode فعلی (`links.uc`, `gen_xray`) را برای مجموعه‌ای از لینک‌ها و تنظیمات ذخیره می‌کنیم. تست Go باید همان JSON را (معادل معنایی) تولید کند. این تضمین می‌کند پورت، رفتار را عوض نکرده.
۲. **Conformance suite برای آداپتور:** مجموعه‌تستی که با هر `Dataplane` اجرا می‌شود (قوانین: vpn/direct/block، lockdown، idempotent بودن Apply). Fake و آداپتور واقعی هر دو باید رد شوند.
۳. **Simulation:** معادل `sim-supervisor.sh` با Fake Runner/Dataplane (کرش xray، نود خراب، backoff).
۴. **دستگاه واقعی:** لینوکس با network namespace (مثل تست AX3000T)، اندروید روی یک گوشی و یک امولاتور، ویندوز در VM.

## ۱۲. ساخت و بسته‌بندی

- Go ثابت‌شده در `go.mod`، ساخت با `-trimpath -ldflags "-s -w"`.
- اندروید: `gomobile bind -target android` → AAR.
- iOS: `gomobile bind -target ios` → xcframework (فقط روی macOS). **هدف حافظه‌ی extension را زود اندازه بگیرید** (سقف حدود ۵۰ مگابایت).
- دسکتاپ: باینری `xguardd` برای `linux/amd64,arm64` و `windows/amd64,arm64`؛ نصب‌کننده‌ی `.deb/.rpm` و MSI یا MSIX.
- هر خروجی مثل OpenWrt با SHA-256 منتشر شود.

## ۱۳. نقاط‌عطف (milestone)

| # | خروجی | معیار پذیرش |
|---|---|---|
| M0 | اسکلت ریپو، CI، golden vectors از ucode | `go test` روی لینک‌های نمونه سبز |
| M1 | ماژول‌های `links` و `xraygen` | خروجی برابر ucode روی همه‌ی vectorها |
| M2 | `model`, `policy`, `supervisor` با Fake | شبیه‌ساز: failover، backoff، lockdown درست |
| M3 | آداپتور لینوکس + UI وب محلی | اجرای واقعی با netns؛ کلاینت‌ها vpn/direct/block می‌شوند؛ kill-switch کار می‌کند |
| M4 | اندروید (بدون root، فقط خود گوشی) | per-app، اتصال/قطع، failover |
| M5 | ویندوز | TUN + WFP kill-switch |
| M6 | اندروید با root (هاتسپات) | per-MAC روی `ap0` |
| M7 | iOS | تونل پایدار زیر سقف حافظه‌ی extension |

## ۱۴. ریسک‌ها و تصمیم‌های باز

- **هاتسپات اندروید** به root و نام اینترفیس هر مدل وابسته است. ممکن است فقط روی چند مدل «پشتیبانی‌شده» ارائه شود.
- **حافظه‌ی iOS:** اگر xray کامل جا نشود، باید ماژول‌ها (مثل geo) را کم کرد یا هسته‌ی سبک‌تر را پشت `Runner` گذاشت.
- **انتشار در فروشگاه‌ها:** سیاست VPN گوگل‌پلی و بازبینی App Store ممکن است مانع شود. مسیر جایگزین (APK در GitHub، F-Droid، TestFlight) از اول برنامه‌ریزی شود.
- **دو پیاده‌سازی منطق (ucode و Go):** تا وقتی OpenWrt ucode می‌ماند، باید golden vectorها نگه‌داری شوند. تصمیم باز: آیا در آینده خود OpenWrt هم روی باینری Go برود؟ (فعلاً خیر؛ بسته‌ی ۱۳۰ کیلوبایتی و بدون باینری معماری‌وابسته ارزشمند است.)
- **تصمیم باز:** xray یا sing-box (بخش ۱۰).

## ۱۵. ساختار ریپازیتوری و شاخه‌ها

**پیشنهاد:** دو ریپازیتوری.

1. `xguard-openwrt` (فعلی): همین‌طور می‌ماند. چرخه‌ی انتشار، CI و مخاطب جداست.
2. `xguard` (جدید، **monorepo**): هسته و همه‌ی اپ‌ها.

```
xguard/
├─ core/                  # ماژول Go
│  ├─ links/ model/ policy/ xraygen/ supervisor/ acct/ api/
│  └─ adapters/ {linux,windows,android,ios,fake}/
├─ apps/
│  ├─ android/            # Kotlin + Compose؛ AAR هسته
│  ├─ ios/                # SwiftUI + Network Extension؛ xcframework هسته
│  └─ desktop/            # Tauri (ویندوز و لینوکس) + UI وب
├─ ui/                    # UI وب مشترک (برگرفته از index.html)
├─ testdata/golden/       # vectorهای تولیدشده از ucode
└─ docs/
```

**چرا monorepo:** تغییر API هسته روی همه‌ی کلاینت‌ها اثر دارد و باید در یک commit و یک CI اصلاح شود. با ریپوی جدا، ماتریس نسخه‌ها (کدام اپ با کدام هسته) خودش کار مستقل می‌شود.

**شاخه‌ها:** برای هر پلتفرم شاخه‌ی بلندمدت نسازید. شاخه‌های بلندمدت واگرا می‌شوند و merge دردناک می‌شود. تفاوت پلتفرم‌ها را با **پوشه** نشان دهید، نه شاخه.
- `main` همیشه قابل‌ساخت؛ شاخه‌های کوتاه `feat/...` و PR.
- انتشار با **تگ‌های پیشوندی**: `core/v0.3.0`، `android/v1.2.0`، `desktop/v1.0.0`، `ios/v1.0.0`.
- CI با فیلتر مسیر: تغییر در `apps/android/**` فقط اندروید را می‌سازد؛ تغییر در `core/**` همه را.
- شاخه‌ی `release/x.y` فقط وقتی لازم است که نسخه‌ی منتشرشده باید hotfix بگیرد.
- رازهای امضا (keystore اندروید، گواهی اپل، گواهی ویندوز) فقط در GitHub Secrets و environmentهای محافظت‌شده‌ی هر پلتفرم.

**اگر بعداً لازم شد جدا کنید:** ریپوی iOS به‌خاطر حساب و امضای Apple یا اندروید به‌خاطر مخزن F-Droid ممکن است جدا شود. چون `core` یک ماژول Go با تگ نسخه است، جدا کردن بعداً ارزان است.
