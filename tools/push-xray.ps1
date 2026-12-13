<#
  Copies xray from this PC to the router over SSH, into the place the router is configured for (RAM or flash), and
  lets the supervisor start it. Use it when the router cannot download xray itself (GitHub and the package feeds
  blocked, no mirror). The router tells which build it needs (`xguardctl arch`); if dist\xray-<arch>.gz is not there
  yet it is downloaded first with build-xray.ps1. The router verifies the sha256 of the unpacked binary.

  usage:  powershell -File tools\push-xray.ps1 [-Router 192.168.1.1] [-User root] [-Arch auto]
#>
param(
  [string]$Router = '192.168.1.1',
  [string]$User = 'root',
  [string]$Arch = 'auto',
  [string]$Dist = (Join-Path $PSScriptRoot '..\dist')
)
$ErrorActionPreference = 'Stop'
if ($Arch -eq 'auto') {
  $Arch = (& ssh -o ConnectTimeout=15 "$User@$Router" 'xguardctl arch').Trim()
  if (-not $Arch) { throw 'the router did not report its architecture (is xguard installed?)' }
  Write-Host "router needs the $Arch build"
}
$gzPath = Join-Path $Dist "xray-$Arch.gz"
if (-not (Test-Path $gzPath)) { & (Join-Path $PSScriptRoot 'build-xray.ps1') -Arch $Arch -Out $Dist }
$gz = (Resolve-Path $gzPath).Path
$sha = ((Get-Content "$gz.sha256" -Raw).Trim() -split '\s+')[0]
if ($sha.Length -ne 64) { throw "bad $gz.sha256" }

Write-Host ("pushing {0:N1} MB to {1}@{2} ..." -f ((Get-Item $gz).Length / 1MB), $User, $Router)
# cmd's "<" redirection is binary-safe (PowerShell pipelines are not)
cmd /c "ssh -o ConnectTimeout=15 $User@$Router `"xguardctl push-xray $sha`" < `"$gz`""
if ($LASTEXITCODE -ne 0) { throw "push failed (exit $LASTEXITCODE)" }
