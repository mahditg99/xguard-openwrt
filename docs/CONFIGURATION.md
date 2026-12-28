# Configuration reference

🇮🇷 [فارسی](CONFIGURATION.fa.md) · 🇬🇧 English · [← README](../README.md)

Everything lives in `/etc/config/xguard` (UCI) and is edited by the web UI, or by hand:

```sh
uci set xguard.main.enabled=1 ; uci commit xguard      # the supervisor notices within ~5 s
```
The supervisor (`xguardd`) watches the file (and `/tmp/dhcp.leases`) and re-applies firewall rules / restarts xray when something changes.

## `config main 'main'`

| Option | Default | Meaning |
|---|---|---|
| `enabled` | `0` | `1` activates the kill-switch, DNS hook and xray. With `0` nothing is blocked or proxied. |
| `node` | *(empty)* | Preferred node (section name). Failover walks the other enabled nodes in file order. |
| `xray_storage` | `ram` | Where the xray binary lives: `ram` (`/tmp/xguard/xray`, downloaded after every boot, nothing written to flash), `flash` (`/usr/share/xguard/xray`, survives reboots and saves ~30 MB of RAM; falls back to RAM when flash is full), `system` (an existing binary, see `xray_path`; never downloaded, replaced or deleted by xguard). See [INSTALL §4](INSTALL.md#4-where-xray-lives-ram-flash-or-system). |
| `xray_path` | `/usr/bin/xray` | The binary used with `xray_storage system` (e.g. from the `xray-core` package). |
| `source` (list) | `github`, `feed` | Where the router downloads xray from, in order, forever: `github` (official release, latest; `github:vX.Y.Z` = that version), `feed` (the `xray-core` package of the router's feeds, binary only), `https://…/xray-{arch}.gz`, `ssh://user@host[:port]/path/xray-{arch}.gz`. `{arch}` = this router's Xray build (`xguardctl arch`). For `.gz` sources `<url>.sha256` = sha256 of the **uncompressed** binary. |
| `bootstrap_dns` | `1.1.1.1 8.8.8.8` | Plain DNS servers used **directly** (not through the tunnel) only to resolve download hosts while xray is not running yet, after the WAN's own resolvers. Change them if they are blocked on your network. |
| `wan_if` (list) | *(detected)* | Interface(s) facing the internet; forwarded traffic from `vpn`/`block` clients towards them is dropped. Not set = the networks of the firewall's masquerading zone(s) (WAN port, `pppoe-wan`, Wi‑Fi client uplink, …; `xguardctl wan` lists them), re-checked while running. |
| `default_mode` | `direct` | Global policy for **every** client, including devices that are not listed anywhere: `direct` = nobody is proxied unless you mark an interface/device `vpn`; `vpn` = everybody (anything not coming from `wan_if`) is proxied and cut off when the tunnel is down, unless you mark an interface/device `direct`. `block` interfaces are always cut off. Access to the router itself (web UI, SSH, DNS, DHCP) is never affected. |
| `dns_remote` | `tcp://1.1.1.1` | List of DNS servers used **through the tunnel**, tried in order (2 s each, 4 s for the last). See *DNS servers* below for the accepted types. With an SSH node (no UDP) a plain IP is asked over TCP. |
| `dns_bypass` | *(empty = the WAN upstream resolver, else `bootstrap_dns`)* | Optional list of resolvers (e.g. `178.22.122.100`) used **directly, outside the tunnel**, only for the domains in your `bypass` list (geo-DNS: local sites resolve to local IPs). Plain IPs are asked by dnsmasq and work even while xray is down; with a `tcp://` or `https://` entry the whole list is asked through xray (see *DNS servers*). If one of the servers has a **private** address (your own DNS server with internal names, e.g. `192.168.2.97`), the listed domains are also taken out of dnsmasq's DNS-rebinding protection, so private answers for them are accepted, from any server of the list. |
| `probe_url` | `https://www.gstatic.com/generate_204` | URL xray's observatory fetches through the tunnel to decide "alive". |
| `probe_interval` | `10` | Seconds between probes. |
| `fail_threshold` | `3` | Dead probes in a row before switching to the next node (`fail_threshold × probe_interval` seconds). |
| `mem_limit` | *(by RAM)* | `GOMEMLIMIT` for xray, MiB (soft limit; Go's GC works harder near it). Not set = 28 / 64 / 128 / 256 for 128 / 256 / 512 MB / more RAM. |
| `rss_kill` | *(by RAM)* | If xray's RSS exceeds this (MiB) it is restarted; the kill-switch stays active meanwhile. Not set = 46 / 110 / 200 / 400. |
| `log_level` | `warning` | xray log level (`debug`, `info`, `warning`, `error`, `none`); the log is a tiny rotating file in RAM. |
| `sniffing` | `0` | xray sniffing. Switched on **automatically** while your `bypass` list contains a domain; set `1` to force it on. Costs a little CPU/RAM. |
| `router_mode` | `direct` | `vpn` sends the router's **own** traffic (opkg, NTP, wget, …) through xray like a VPN device; it fails closed while xray is down (run `opkg update` / install packages first, or switch back to `direct`). Not proxied: loopback/LAN destinations, the `bypass` list, xray's own connections (socket mark `0xff`). SSH nodes must use an IP address as `host`. |
| `block_quic` | `1` | Drop UDP/443 so browsers fall back to TCP (always on for SSH nodes). |
| `time_hosts` | `1.1.1.1 neverssl.com` | Hosts queried over plain HTTP (port 80) for the `Date:` header, used to fix the router clock (no RTC; NTP may be blocked). |
| `redir_port`, `tproxy_port`, `dns_port`, `socks_port`, `ssh_socks_port`, `metrics_port` | `12345`, `12346`, `15353`, `10808`, `10809`, `11111` | Local ports of xray's inbounds / the SSH SOCKS helper / the metrics endpoint. Change only on conflicts. |

### DNS servers

`dns_remote` and `dns_bypass` take several servers (`list`, or one `option` with spaces between them). Nothing has to be installed: xray speaks all of these.

| Entry | Type |
|---|---|
| `1.1.1.1`, `1.1.1.1:5353` | plain DNS (an address, not a name) |
| `tcp://1.1.1.1`, `tcp://host:port` | DNS over TCP |
| `https://1.1.1.1/dns-query`, `https://dns.google` | DNS over HTTPS (default path `/dns-query`) |

```
	list dns_remote 'https://1.1.1.1/dns-query'
	list dns_remote 'tcp://8.8.8.8'
	list dns_bypass '178.22.122.100'
	list dns_bypass '185.51.200.2'
```

- dnsmasq only speaks plain DNS. A `tcp://` or `https://` entry in `dns_bypass` therefore moves the whole list to xray (asked in order, sent out directly): while xray is down the exempted domains do not resolve. With plain IPs only they do.
- The servers are asked in the order of the list; the next one is used only when the one before does not answer (for several plain servers in `dns_bypass` xguard sets dnsmasq's `strictorder` and restores your value afterwards). "No such name" is an answer too: with internal names put your internal DNS server first, and any server after it should know the same names, otherwise it can answer "no such name" during a hiccup of the first.
- The name in a `dns_bypass` URL is looked up with `bootstrap_dns`.
- DNS over TLS and DNS over QUIC are not supported (xray has no DoT, and sends DoQ only outside the tunnel). Invalid entries are refused by the web UI and ignored, with a warning in the log, in the config file.

## `config node '<id>'`

| Option | Meaning |
|---|---|
| `name` | Label shown in the UI. |
| `enabled` | `0` excludes the node from failover. |
| `type` | `link` (share link), `json` (raw xray outbound), `ssh` (SSH tunnel). |
| `link` | `vless://`, `vmess://` (base64 JSON), `trojan://`, `ss://` (SIP002 / legacy / plain), `socks://`. |
| `json` | One xray outbound object, **or an array = chain**: element 0 is the exit, each next element is its upstream (`dialerProxy` is set automatically). Tags are assigned by xguard. |
| `host`, `port`, `user` | SSH server (type `ssh`). |
| `password` | SSH password (uses `sshpass`). Empty → key authentication. |
| `keyfile` | Private key path, default `/etc/xguard/id_ed25519` (create or add the key in the web UI: *Nodes → SSH key*, or `xguardctl genkey`). Used only when `password` is empty. |

Link parameters understood: `type` (tcp/raw, ws, grpc, httpupgrade, xhttp/splithttp, kcp), `security` (none/tls/reality), `sni`, `host`, `path`, `serviceName`, `mode`, `alpn`, `fp`, `flow`, `encryption`, `pbk`, `sid`, `spx`, `headerType`, `seed`, `allowInsecure`, `extra` (xhttp). Anything else: use a `json` node.

Examples:
```
config node 'home'
	option name 'VLESS Reality'
	option type 'link'
	option link 'vless://UUID@1.2.3.4:443?type=tcp&security=reality&sni=www.example.com&fp=chrome&pbk=KEY&sid=ab12&flow=xtls-rprx-vision#reality'

config node 'wg'
	option name 'WireGuard'
	option type 'json'
	option json '{"protocol":"wireguard","settings":{"secretKey":"…","address":["10.0.0.2/32"],"peers":[{"publicKey":"…","endpoint":"1.2.3.4:51820"}]}}'

config node 'ssh1'
	option name 'my server'
	option type 'ssh'
	option host '203.0.113.20'
	option user 'root'
	option password 'secret'
```

## `config iface`

```
config iface
	option name 'phy0-ap0'     # kernel device name: ls /sys/class/net
	option mode 'vpn'          # vpn | direct | block
```
- `vpn`: TCP → xray (REDIRECT), UDP → xray (TPROXY); anything that would be forwarded to the WAN is dropped.
- `direct`: untouched (but its DNS still goes through the tunnel).
- `block`: nothing may reach the WAN.
- Interfaces not listed are untouched. Traffic to private ranges (10/8, 172.16/12, 192.168/16, 169.254/16, 224/4, …) and to the router itself is never sent through the VPN.

## Editing a node (fragment, fingerprint, MTU, …)

In the web UI (*Nodes → Edit*) every node opens as a **form**, one box per area: *Connection* (address, port, UUID/password, flow, encryption), *Transport* (TCP, WebSocket, gRPC, HTTPUpgrade, XHTTP, mKCP with path/host/serviceName/mode/header/seed/**MTU**/TTI), *Security* (none, TLS, REALITY with SNI, **fingerprint**, ALPN, public key, short ID, SpiderX, allowInsecure) and *Advanced* (**Fragment**, Mux, TCP Fast Open). Choices are drop-downs with the valid values. Saving stores the node as the equivalent xray outbound (the original link is not kept). Protocols without a form (e.g. WireGuard) are edited as raw JSON. A JSON array is a chain: the first element is the exit, later ones are dialer hops; the Fragment option adds such a hop (a `freedom` outbound) automatically.

## `config device` — per-device override

```
config device
	option mac 'aa:bb:cc:dd:ee:ff'     # or: option ip '192.168.5.50'
	option mode 'direct'               # direct | vpn
```
`direct` skips the VPN even on a `vpn` interface; `vpn` forces the VPN on a `direct` interface.

## `config bypass`

```
config bypass
	list cidr '203.0.113.0/24'
	list cidr '8.8.8.8'
	list cidr 'example.ir'              # domain + all its sub-domains
	list cidr '*.ir'                    # every site under the .ir suffix
	list cidr 'full:www.bank.example'   # exactly this host
	list cidr 'keyword:shaparak'        # any host containing the word
```
Destinations that clients on `vpn` interfaces may reach **directly**, outside the tunnel. Interfaces in `block` mode are not affected. Two kinds of entries (the option is called `cidr` for historical reasons):

| Entry | Handled by | Behaviour |
|---|---|---|
| IPv4 or CIDR (`203.0.113.0/24`) | nftables | Never reaches xray and is exempt from the kill-switch, so it stays reachable **even while xray/the tunnel is down**. IPv4 only. |
| Domain (`example.ir`, `*.ir`, `domain:example.ir`, `full:www.example.ir`, `keyword:bank`) | xray routing rule → `direct` | Matched by the TLS SNI / HTTP Host / QUIC name that xray sniffs (sniffing is enabled automatically). A bare `example.ir` means the domain **and its sub-domains**; `*.ir` (or `.ir`) means **every site under that suffix** (a whole TLD such as `*.ir`, or `*.co.uk`). Only a leading `*.` is a wildcard: `a*.ir`, `*` and a bare `ir` are rejected. The traffic still passes through xray, so while xray is down these domains are **cut off like everything else** (the kill-switch holds). |

- `geosite:` / `geoip:` are **not supported** (the `.dat` files are not shipped and xray would refuse to start), neither is a bare word like `localhost`. Invalid entries are rejected by the web UI; in a hand-edited config they are ignored and written to `xguardctl logs` as `config warning`.
- A domain rule cannot see traffic that carries no name (plain IP, encrypted SNI/ECH); such traffic simply goes through the VPN.
- To also resolve these domains outside the tunnel set `dns_bypass` (see above).
- **Working even while xray is down:** `domain:`/`full:` entries are also given to dnsmasq as a direct upstream (`server=/domain/ip`, works with the stock dnsmasq) and, **if dnsmasq was built with nftset (package `dnsmasq-full`)**, their resolved addresses go into the nft set `bypass_dyn`, which the kill-switch and the redirect skip, exactly like an IP entry. With the stock dnsmasq (`dnsmasq --version` shows `no-nftset`) domains still work whenever xray is running, which now includes a dead node (xray is no longer restarted for a single node). `keyword:` entries can only use the xray rule.
- Use sparingly: every entry deliberately punches a hole in the VPN (not in the kill-switch).

## `config block` — blacklist

```
config block
	list target 'windowsupdate.com'    # domain + all sub-domains (also full: / keyword: / *.suffix)
	list target '203.0.113.5'          # IPv4 or CIDR
```
Destinations **nobody** may reach, VPN or direct; it wins over `config bypass`.
- IPv4/CIDR: dropped by nftables for every client (access to the router itself is never affected).
- Domains: dnsmasq answers "no such name" (`server=/domain/`) and xray refuses the sniffed name for tunnelled connections. A `direct` client that uses its own DNS (DoH) can get past a domain entry — block the addresses too. `keyword:` only works for tunnelled connections.
- Works while xguard is enabled. The web UI (tab *Blocking*) has ready-made lists for Windows / Apple / Google Play / Xiaomi background downloads, and **block for everybody / only this device** buttons next to every entry of the usage report.

## `config ublock` — per-user blacklist

```
config ublock
	option name 'kid'
	option mac 'aa:bb:cc:dd:ee:ff'     # or: option ip '192.168.5.60'
	option enabled '1'
	list target 'instagram.com'        # domain + all sub-domains (also *.suffix / full:host)
	list target 'keyword:game'         # tunnelled (VPN) connections only
	list target '203.0.113.0/24'       # IPv4 or CIDR
```
Destinations only **this** client may not reach; everybody else is unaffected. Any number of users; the same site can be blocked for several users. The global `config block` wins over it, and it wins over `config bypass`.

How it is enforced:
| Entry | Mechanism |
|---|---|
| IPv4 / CIDR | nft set `ub<N>_ip`, dropped in prerouting for that client only (before the redirect to xray, so for VPN and direct traffic alike). |
| Domain | The addresses the domain resolves to go into the nft set `ub<N>_dyn` (by dnsmasq-full's nftset the moment it answers; with plain dnsmasq from the DNS log within `acct_interval` seconds) and are dropped for that client only. DNS itself still answers — the connection is what is refused. |
| Domain / `keyword:` for VPN traffic | Additionally an xray rule refuses the client's tunnelled connections by the sniffed TLS/HTTP name (`source` + `domain`), which also catches clients using their own DNS (DoH). |

- Identify the client by **MAC** when it gets its address from DHCP (the IP may change); a MAC entry matches its packets directly and resolves its current addresses for the xray rule.
- Caveats: a *direct* client with its own DNS (DoH/DoT) can reach a blocked domain unless you add its IPs; sites sharing a CDN address with a blocked domain are blocked for that user too; removing a domain from the list frees its addresses at once.
- In the web UI: tab **Blocking** (per-user editor with quick lists: Instagram, TikTok, YouTube, Telegram, …), or **only this device** in the usage report (creates the user's entry automatically, by MAC when the DHCP lease is known).

## `config limit`

```
config limit
	option name 'kid'
	option ip '192.168.5.60'       # or: option mac '…' / option iface 'phy1-ap0'
	option down '4000'             # kbit/s, 0 or empty = unlimited
	option up '1000'
```
Implemented as nftables byte-rate **policers**: excess packets are dropped and TCP slows down. `mac` limits are applied to uploads by MAC and to downloads by the IPs found in `/tmp/dhcp.leases`.

## Usage report and daily quotas (`config quota`)

xguard counts the traffic of **every client IP** in two classes and can give selected users a **daily allowance per class**. When a user uses up a class, only that class is slowed down (or cut off), for the rest of the day.

| Class | What it is | Where it is counted |
|---|---|---|
| **whitelist** (`wl`) | Everything that does **not** enter the tunnel: destinations you exempted by IP/CIDR or by domain (the exempted domains' addresses are put into `bypass_dyn`), and clients/interfaces set to `direct`. | forward hook, between a LAN client and `wan_if` |
| **vpn** (`vpn`) | Connections xguard redirected to xray (they are tagged `ct mark 0x58……`). | input (client → xray) and output (xray → client) |

An exempted domain counts as `wl` only if its address is known to the router: the client must resolve it through the router's DNS. With DoH/DoT, or for a `keyword:` entry until the next harvest (up to 30 s), the connection still enters xray (which sends it directly) and is counted as `vpn`.

### Default allowance

`config main` options `def_wl_mb`, `def_wl_kbps`, `def_vpn_mb`, `def_vpn_kbps` (same meaning as in `config quota`) apply to **every client without its own quota** that is not excepted from `default_mode`, each client counted separately:

| `default_mode` | excepted (no default) | allowances used |
|---|---|---|
| `direct` | devices / interfaces set to `vpn` | `def_wl_*` only |
| `vpn` | devices / interfaces set to `direct` | `def_wl_*` and `def_vpn_*` |

Clients are found from the ARP table, DHCP leases and today's traffic; a new one is covered within about 30 s (what it used until then counts). `0` or empty volume = no default.

```
config quota
	option name 'ali'
	option ip '192.168.5.60'      # or: option mac 'aa:bb:cc:dd:ee:ff' (all of its DHCP addresses)
	option wl_mb '2048'           # whitelist allowance per day in MiB; 0 or missing = unlimited (count only)
	option wl_kbps '128'          # whitelist speed (kbit/s, both directions) once the allowance is used up; 0 = cut off
	option vpn_mb '512'           # vpn allowance per day in MiB
	option vpn_kbps '64'          # vpn speed once it is used up; 0 = cut off
```

- The allowance is enforced **inside the kernel** (nftables `quota` + `limit` objects), so the slow-down starts at the exact byte, not at the next poll.
- **Reset**: once a day at `reset_time` (router-local time = UTC + `tz_offset` minutes; defaults `00:00` and `210` = Tehran). The finished day is kept as a report. `xguardctl usage-reset [ip:1.2.3.4|mac:aa:…]` or the **Reset** button zeroes one user at any time.
- **A reboot does not lose the numbers**: usage is written to flash (`/etc/xguard/acct/day-YYYYMMDD.json.gz`, a few KB per day) every `acct_save` seconds (default 600) and at shutdown, and the ruleset is re-seeded with it at boot. A power cut can lose at most the last `acct_save` seconds. There is no RTC: a router clock that is behind the last saved time never starts a new day.
- Throttled users keep working (slowly); nothing is blocked unless you set the speed to `0`.

**Report** (web UI → *Usage*, or `xguardctl usage [YYYYMMDD]` as JSON): per client IP, the bytes of both classes and a breakdown per **site / app**. Sites come from dnsmasq's query log (kept in RAM only, `/tmp/xguard/dns.log`, max ~256 KB): the name the client *asked for* is used, so `www.instagram.com` is not hidden behind a CDN name. The web UI groups sites into apps (YouTube, Instagram, Telegram, …) with a built-in list. Telegram's address ranges are recognised without DNS. Traffic whose name cannot be known (DoH/DoT, hard-coded IPs) is shown by IP.

Options in `config main`:

| Option | Default | Meaning |
|---|---|---|
| `accounting` | `1` | Counting, reports and quotas. `0` removes the counting rules and restores dnsmasq's own logging settings. |
| `reset_time` | `00:00` | When the accounting day starts (router-local). |
| `tz_offset` | `210` | Minutes between UTC and the router-local time (Tehran = 210; the router itself may run on UTC). |
| `acct_days` | `7` | Day reports kept on flash. |
| `acct_save` | `600` | Seconds between flash writes (flash wear: one small write per interval). |
| `acct_interval` | `30` | Seconds between harvests of the kernel counters. |

Limits and caveats:
- IPv4 only. Needs the firewall's *flow offloading* to be off (OpenWrt default); offloaded flows bypass nftables and would not be counted.
- Each class keeps up to 4096 (client, remote IP) pairs for 5 minutes in the kernel; if a client opens more than that (e.g. BitTorrent) the extra bytes are still in the client's total but shown as "not itemised".
- The per-site view is as accurate as DNS: several sites on one CDN address are attributed to the one that was resolved last.
- The report lists every client that sent traffic through the router; the stored day files contain the sites a person visited. Delete them with **Clear reports** / `xguardctl usage-clear`.
- Accounting works only while xguard is enabled (the counters live in its nftables table).

## CLI: `xguardctl`

| Command | |
|---|---|
| `status` | Supervisor state (`status`, `node`, `alive`, `delay`, `rss_kb`, `avail_kb`, `restarts`, `xray_version`, `xray_storage`, `xray_where`, …) |
| `logs` | Last lines of the `xguardd`, xray and ssh logs |
| `restart` / `next` | Restart xray / switch to the next node |
| `update-xray` | Drop the current xray binary and fetch it again from `source` (not with `xray_storage system`) |
| `fetch-xray` | Download xray now into its configured place, also while xguard is disabled |
| `push-xray [sha256]` | Read `xray-<arch>.gz` from stdin into the configured place (see [INSTALL.md](INSTALL.md)) |
| `arch` | The Xray-core build this router needs (`arm64-v8a`, `mips32le`, …) |
| `wan` | The interfaces treated as internet uplinks (configured or detected) |
| `enable` / `disable` | Set `main.enabled` |
| `usage [YYYYMMDD]` | Report as JSON: per client IP the bytes of both classes and per site; quota users |
| `usage-reset [key]` | Zero the daily usage of one quota user (`ip:1.2.3.4`, `mac:aa:…`) or of all |
| `usage-clear` | Delete the stored reports |
| `genkey` | Create `/etc/xguard/id_ed25519` and print the public key |
| `test-config <node>` | Run `xray run -test` on the generated config |

Status values: `running`, `degraded` (tunnel down, kill-switch active), `starting`, `restarting`, `fetching-xray`, `need-xray`, `updating`, `no-node`, `disabled`, `error`.
