<#
.SYNOPSIS
  Launches (or reuses) a logged-in Chrome window with the remote-debugging port
  open, so the `chrome-attached` MCP server can drive it.

.DESCRIPTION
  Chrome enforces one process per --user-data-dir. This script uses a dedicated
  debug profile so it never collides with your everyday Chrome, and the
  startup-only --remote-debugging-port flag actually takes effect.

  If the port is already live, it does NOT relaunch (that would just open a tab
  in the running instance). With -Url it opens that page instead.

.PARAMETER Url
  Optional page to open on launch (e.g. https://www.youtube.com).

.PARAMETER Port
  Debug port. Default 9222. Must match the --browserUrl in the chrome-attached
  MCP server registration in ~/.claude.json.

.EXAMPLE
  ./start-debug-chrome.ps1
  ./start-debug-chrome.ps1 -Url https://example.com
#>
[CmdletBinding()]
param(
  [string]$Url,
  [int]$Port = 9222,
  [string]$ProfileDir = (Join-Path $env:USERPROFILE "chrome-debug-profile")
)

$ErrorActionPreference = 'Stop'

function Test-DebugPort {
  param([int]$Port)
  try {
    $r = Invoke-WebRequest "http://127.0.0.1:$Port/json/version" -UseBasicParsing -TimeoutSec 3
    return ($r.StatusCode -eq 200)
  } catch { return $false }
}

# 1) Already running? Don't relaunch, just (optionally) open the URL in a new tab via CDP.
if (Test-DebugPort -Port $Port) {
  Write-Host "Debug Chrome already live on port $Port."
  if ($Url) {
    try {
      Invoke-WebRequest "http://127.0.0.1:$Port/json/new?$Url" -Method Put -UseBasicParsing -TimeoutSec 5 | Out-Null
      Write-Host "Opened $Url in a new tab."
    } catch {
      Write-Host "Could not open tab via CDP ($($_.Exception.Message)). The chrome-attached MCP tools can navigate instead."
    }
  }
  return
}

# 2) Locate Chrome.
$chrome = @(
  "C:\Program Files\Google\Chrome\Application\chrome.exe",
  "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $chrome) {
  throw "Could not find chrome.exe in the standard install locations. Edit this script's path list."
}

# 3) Launch with the debug port on the dedicated profile.
$chromeArgs = @("--remote-debugging-port=$Port", "--no-first-run", "--no-default-browser-check", "--user-data-dir=`"$ProfileDir`"")  # quoted: the path may hold spaces
if ($Url) { $chromeArgs += $Url }
Start-Process $chrome -ArgumentList $chromeArgs

# 4) Wait for the port to come up.
$deadline = 10
for ($i = 0; $i -lt $deadline; $i++) {
  Start-Sleep -Seconds 1
  if (Test-DebugPort -Port $Port) {
    $info = (Invoke-WebRequest "http://127.0.0.1:$Port/json/version" -UseBasicParsing).Content
    Write-Host "Debug Chrome is up on port $Port (profile: $ProfileDir)."
    Write-Host $info
    return
  }
}
throw "Launched Chrome but port $Port never came up within $deadline s. Is another Chrome holding the profile dir?"
