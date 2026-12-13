# Building and releasing

🇮🇷 [فارسی](BUILD.fa.md) · 🇬🇧 English · [← README](../README.md)

## Repository layout

```
files/    package payload: exactly what is installed on the router (shell, ucode, web UI) - architecture independent
tools/    build-ipk.sh  build-apk.sh  stage-files.sh  pkg-*.sh  install.sh  build-release.sh
          build-xray.{sh,ps1}  push-xray.ps1  mirror/
tests/    test-features.sh  test-acct.sh  sim-supervisor.sh  xguard.sample (example config)
docs/     this documentation (English + Persian)
.github/  workflows: ci (syntax + all test suites on OpenWrt 22.03/23.05/24.10/25.12), release (on a tag)
```

xguard is shell + ucode + HTML only, so **one** package serves every router and CPU. Only xray-core is per CPU, and the router downloads that itself.

## Publishing a release on GitHub

1. When committing from **Windows**, keep the scripts executable for Linux users: after `git add -A` run
   `git update-index --chmod=+x tools/*.sh tools/mirror/*.sh tests/*.sh files/usr/sbin/* files/usr/libexec/xguard/fetch files/etc/init.d/xguard files/etc/uci-defaults/90-xguard`
2. Tag and push:
   ```sh
   git tag v2.0.0
   git push origin v2.0.0
   ```
3. The **release** workflow builds and publishes:
   | Asset | |
   |---|---|
   | `xguard_<ver>-1_all.ipk` | OpenWrt 22.03 / 23.05 / 24.10 (opkg) |
   | `xguard-<ver>-r1.apk` | OpenWrt 25.12+ (apk; unsigned → `apk add --allow-untrusted`) |
   | `install.sh` | the installer, with this repository and tag filled in |
   | `xguard-<tag>-<arch>.tar.gz` | one bundle per CPU (12): both packages + `install.sh` + that CPU's xray — offline install on routers without GitHub access |
   | `xray-<arch>.gz`, `.sha256`, `xray.version` | official Xray-core for every CPU (mips32le, mips32, mips64(le), arm64-v8a, arm32-v7a/v6/v5, 64, 32, riscv64, loong64) — for mirrors and `push-xray` |
   | `SHA256SUMS` | |

   Tags starting with `v0.` or containing `-rc` are marked *pre-release*. *Actions → release → Run workflow* rebuilds without a tag (inputs `tag`, `xray`).

## Building locally

```sh
tools/build-ipk.sh v2.0.0 release        # bash, GNU tar, gzip
tools/build-apk.sh v2.0.0 release        # needs apk-tools 3 ("apk mkpkg"), else runs it in an alpine:3.23 container (docker)
tools/build-release.sh v2.0.0 owner/repo # everything above + install.sh + xray files (XRAY=0 skips those)
```
Works on Linux and under Git Bash on Windows (with Docker Desktop for the apk). OpenWrt's own `apk` binary is built without `mkpkg`; Alpine's apk-tools 3 has it.

What goes into both packages:
- the payload of `files/` (`tools/stage-files.sh` sets the modes and stamps the version),
- the dependency list of `tools/pkg-meta.sh`,
- post-install / pre-remove scripts: OpenWrt's `default_postinst` / `default_prerm` (enable + start the init script, run `uci-defaults`) plus `tools/pkg-postinst.sh` / `pkg-prerm.sh`. The apk additionally carries `/lib/apk/packages/xguard.list` and `.conffiles`, as OpenWrt's own apk packages do.

`dnsmasq-full` is deliberately not a dependency: it conflicts with the preinstalled `dnsmasq`, which would make a plain `opkg install` fail. `install.sh` swaps it.

### xray files (optional)

```sh
tools/build-xray.sh v26.11.9 dist                          # all CPUs  -> dist/xray-<arch>.gz (+ .sha256)
ARCHES="arm64-v8a mips32le" tools/build-xray.sh latest dist
powershell -File tools\build-xray.ps1 -Arch arm64-v8a      # Windows, one CPU
```
Each official zip is verified against the project's `.dgst`; for 32-bit MIPS the soft-float binary is taken (OpenWrt's MIPS userland is soft-float).

## Tests

All three suites run the **real** ucode generators / supervisor in a sandbox under `/tmp` with stubbed `nft`, `ip`, `uci`; they never touch the network configuration. Run them on a router, or on a PC in OpenWrt's rootfs containers (that is what CI does):

```sh
for v in 22.03.7 23.05.5 24.10.4 25.12.0; do
  docker run --rm -v "$PWD:/x:ro" openwrt/rootfs:x86-64-$v sh -c '
    mkdir -p /var/lock /tmp/xgsim/lib /tmp/xgacct/lib /tmp/xgfeat/lib
    for d in xgsim xgacct xgfeat; do cp /x/files/usr/lib/xguard/* /tmp/$d/lib/; done
    cp /x/files/usr/sbin/xguardd /tmp/xgsim/lib/
    sh /x/tests/test-features.sh; sh /x/tests/test-acct.sh; sh /x/tests/sim-supervisor.sh'
done
```

| Suite | Covers |
|---|---|
| `test-features.sh` | per-user blacklists (nft, xray, dnsmasq nftset grouping), xray storage paths, CPU → Xray build mapping, WAN detection, memory sizing |
| `test-acct.sh` | accounting, quotas, reports, persistence |
| `sim-supervisor.sh` | supervisor: guard, failover, crash restart, hold/update, disable |

Validate generated xray configs with a real binary:
```sh
XGUARD_CONFDIR=<dir with a file named "xguard"> ucode files/usr/lib/xguard/gen.uc xray <node-id> > cfg.json
xray run -test -c cfg.json
```

## Compatibility notes (for contributors)

- **ucode 2022 (OpenWrt 22.03)**: `cursor.foreach()` does not load the package — always use `xg_cursor()` from `core.uc` (calls `load()`); there is no `slice()` builtin — use `aslice()`; `json(null)` throws. Functions must be declared before the functions that call them (no hoisting).
- **xray config**: outbounds are generated in the classic `vnext` / `servers` form (`compat_outbound()` in `core.uc`), which every xray version reads; the flat form is only used internally (link parser, web UI).
- **busybox** has no `pkill`, `nc -w`, `unzip`, fractional `sleep`; `kill -0` succeeds on zombies — use `pid_alive`. `pgrep -f` patterns must not match the caller's own command line.
- **uclient-fetch** reports a failed name lookup as "Operation not permitted". While xguard is enabled the router resolves through the tunnel; the fetcher adds per-domain upstreams through dnsmasq's servers file (`/tmp/xguard/dnsmasq.servers`) for the duration of a download.
- `gen.uc xray|nft|lockdown|nftsets|wanifs|arch|xraybin|…` turns `/etc/config/xguard` into the xray JSON and the nftables ruleset; `links.uc` parses share links; `acctlib.uc` does the accounting; the web UI is one static file talking to the `rpcd` plugin `xguard.uc` through `/ubus`.
