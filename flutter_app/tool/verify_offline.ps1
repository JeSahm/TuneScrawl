<#
.SYNOPSIS
  Proves TuneScrawl boots and records with no internet and no backend.

.DESCRIPTION
  Opens the running app in headless Chrome with every host except localhost made
  unreachable, logs every network request over the DevTools protocol, checks the
  record screen rendered, and (with -FakeMic) presses record and stop using
  Chrome's built-in fake microphone. Fails if any request leaves localhost.

  Start the app first, from flutter_app/:
    $env:PUB_CACHE = "..\tools\pub-cache"
    ..\tools\flutter\bin\flutter.bat run -d web-server --release --no-web-resources-cdn --web-port 8080

.EXAMPLE
  powershell -File tool\verify_offline.ps1 -FakeMic -Screenshot build\offline.png
#>
param(
  [string]$Url = "http://localhost:8080/",
  [string]$Screenshot = "",
  [switch]$FakeMic,
  [int]$Port = 9335,
  [string]$Chrome = "C:\Program Files\Google\Chrome\Application\chrome.exe"
)
$ErrorActionPreference = "Stop"
$origin = ([Uri]$Url).GetLeftPart([UriPartial]::Authority)

$profileDir = Join-Path $env:TEMP ("tunescrawl-offline-" + [Guid]::NewGuid().ToString("N"))
$chromeArgs = @(
  "--headless=new", "--disable-gpu", "--no-first-run", "--window-size=1100,760",
  "--remote-debugging-port=$Port", "--user-data-dir=$profileDir",
  # Every host except localhost fails to resolve: no internet for this browser.
  # Quoted by hand: Start-Process doesn't quote arguments that contain spaces.
  '"--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost"',
  "about:blank"
)
if ($FakeMic) { $chromeArgs += "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream" }
$proc = Start-Process $Chrome -ArgumentList $chromeArgs -PassThru

$socket = New-Object System.Net.WebSockets.ClientWebSocket
$script:pending = $null
$script:nextId = 0
$script:replies = @{}
$requests = New-Object System.Collections.Generic.List[string]
$failures = New-Object System.Collections.Generic.List[string]

function Receive-Messages([int]$ms) {
  $deadline = [DateTime]::Now.AddMilliseconds($ms)
  while ([DateTime]::Now -lt $deadline) {
    if (-not $script:pending) {
      $script:buffer = New-Object byte[] 4194304
      $script:stream = New-Object IO.MemoryStream
      $script:pending = $socket.ReceiveAsync([ArraySegment[byte]]$script:buffer, [Threading.CancellationToken]::None)
    }
    $left = [int][Math]::Max(1, ($deadline - [DateTime]::Now).TotalMilliseconds)
    if (-not $script:pending.Wait($left)) { return }
    $r = $script:pending.Result
    $script:stream.Write($script:buffer, 0, $r.Count)
    $script:pending = $null
    if (-not $r.EndOfMessage) {
      # Keep the partial message; continue reading into the same stream.
      $script:keep = $script:stream
      $script:pending = $socket.ReceiveAsync([ArraySegment[byte]]$script:buffer, [Threading.CancellationToken]::None)
      $script:stream = $script:keep
      continue
    }
    $msg = [Text.Encoding]::UTF8.GetString($script:stream.ToArray()) | ConvertFrom-Json
    if ($msg.id) { $script:replies[[int]$msg.id] = $msg }
    elseif ($msg.method -eq "Network.requestWillBeSent") { $requests.Add($msg.params.request.url) }
    elseif ($msg.method -eq "Network.loadingFailed") { $failures.Add("$($msg.params.errorText) $($msg.params.requestId)") }
  }
}

function Invoke-Cdp([string]$method, $params = @{}) {
  $script:nextId++
  $id = $script:nextId
  $json = @{ id = $id; method = $method; params = $params } | ConvertTo-Json -Compress -Depth 8
  $bytes = [Text.Encoding]::UTF8.GetBytes($json)
  $socket.SendAsync([ArraySegment[byte]]$bytes, "Text", $true, [Threading.CancellationToken]::None).Wait()
  $deadline = [DateTime]::Now.AddSeconds(30)
  while (-not $script:replies.ContainsKey($id) -and [DateTime]::Now -lt $deadline) { Receive-Messages 200 }
  $script:replies[$id]
}

function Get-PageText {
  $js = "(() => { const t = [document.body.innerText]; document.querySelectorAll('[aria-label]').forEach(e => t.push(e.getAttribute('aria-label'))); return t.join('\n'); })()"
  (Invoke-Cdp "Runtime.evaluate" @{ expression = $js; returnByValue = $true }).result.result.value
}

function Click-Label([string]$label) {
  # Flutter's accessibility tree names a button by aria-label or by its text,
  # depending on the version; accept either, and prefer real buttons.
  $js = "(() => { const name = e => (e.getAttribute('aria-label') || e.textContent || '').trim(); const all = [...document.querySelectorAll('flt-semantics, [role=button], button')]; const e = all.find(e => e.getAttribute('role') === 'button' && name(e) === '$label') || all.find(e => name(e) === '$label'); if (!e) return false; e.click(); return true; })()"
  (Invoke-Cdp "Runtime.evaluate" @{ expression = $js; returnByValue = $true }).result.result.value
}

function Wait-ForText([string]$text, [int]$seconds) {
  $deadline = [DateTime]::Now.AddSeconds($seconds)
  while ([DateTime]::Now -lt $deadline) {
    $page = Get-PageText
    if ($page -and $page.Contains($text)) { return $true }
    Receive-Messages 500
  }
  return $false
}

$ok = $true
try {
  $target = $null
  for ($i = 0; $i -lt 80 -and -not $target; $i++) {
    Start-Sleep -Milliseconds 250
    try { $target = (Invoke-RestMethod "http://127.0.0.1:$Port/json") | Where-Object { $_.type -eq "page" } | Select-Object -First 1 } catch {}
  }
  if (-not $target) { throw "Chrome did not start its DevTools endpoint on port $Port." }
  $socket.ConnectAsync([Uri]$target.webSocketDebuggerUrl, [Threading.CancellationToken]::None).Wait()

  Invoke-Cdp "Network.enable" | Out-Null
  Invoke-Cdp "Page.enable" | Out-Null
  if ($FakeMic) {
    # Headless Chrome still asks before using even the fake microphone.
    $grant = Invoke-Cdp "Browser.grantPermissions" @{ origin = $origin; permissions = @("audioCapture") }
    if ($grant.error) { Write-Host "Could not grant microphone permission: $($grant.error.message)" -ForegroundColor Yellow }
  }
  Invoke-Cdp "Page.navigate" @{ url = $Url } | Out-Null

  # Flutter draws to a canvas; turning on its accessibility tree exposes the
  # text so the check can read what rendered.
  $rendered = $false
  $deadline = [DateTime]::Now.AddSeconds(60)
  while (-not $rendered -and [DateTime]::Now -lt $deadline) {
    Receive-Messages 1000
    Invoke-Cdp "Runtime.evaluate" @{ expression = "document.querySelector('flt-semantics-placeholder')?.click()" } | Out-Null
    $rendered = Wait-ForText "Got a tune in your head? Hum it." 2
  }
  Write-Host ("Record screen rendered:         " + $(if ($rendered) { "yes" } else { "NO" }))
  if (-not $rendered) { $ok = $false }

  if ($FakeMic -and $rendered) {
    $started = (Click-Label "Record an idea") -and (Wait-ForText "Recording" 10)
    Write-Host ("Recording started (fake mic):   " + $(if ($started) { "yes" } else { "NO" }))
    Receive-Messages 3000
    $stopped = (Click-Label "Stop and write it down") -and (Wait-ForText "Record another idea" 10)
    $page = Get-PageText
    $outcome = if ($page -match "Sheet music, \d+ notes") { $Matches[0] } elseif ($page -match "No notes written for this take") { "refused as unreliable (expected for a test beep)" } else { "none" }
    Write-Host ("Stopped and transcribed:        " + $(if ($stopped) { "yes, $outcome" } else { "NO" }))
    if (-not ($started -and $stopped)) { $ok = $false }
  }

  Receive-Messages 1500
  if ($Screenshot) {
    $shot = Invoke-Cdp "Page.captureScreenshot" @{ format = "png" }
    [IO.File]::WriteAllBytes((Join-Path (Get-Location) $Screenshot), [Convert]::FromBase64String($shot.result.data))
    Write-Host "Screenshot:                     $Screenshot"
  }
}
finally {
  try { $socket.Dispose() } catch {}
  try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch {}
}

$outside = @($requests | Where-Object { -not ($_.StartsWith($origin) -or $_.StartsWith("data:") -or $_.StartsWith("blob:")) })
Write-Host ("Requests made:                  " + $requests.Count + " (all to $origin, data: or blob:)" * ($outside.Count -eq 0))
if ($outside.Count) {
  $ok = $false
  Write-Host "Requests that left the machine:" -ForegroundColor Red
  $outside | Sort-Object -Unique | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
}
if ($requests.Count -eq 0) { $ok = $false; Write-Host "No requests were logged at all, so the check proved nothing." -ForegroundColor Red }

if ($ok) { Write-Host "PASS: TuneScrawl ran with no internet and no backend." -ForegroundColor Green; exit 0 }
Write-Host "FAIL" -ForegroundColor Red
exit 1
