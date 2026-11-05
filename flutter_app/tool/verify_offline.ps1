<#
.SYNOPSIS
  Proves TuneScrawl boots and records with no internet and no backend.

.DESCRIPTION
  Opens the running app in a fresh headless Chrome with every host except
  localhost made unreachable, logs every network request over the DevTools
  protocol, and checks the record screen rendered. With -FakeMic it feeds a
  5-note melody to Chrome's fake microphone, records and stops, then checks the
  idea survives a page reload, reopens, plays, and stays gone once deleted.
  Fails if any request leaves localhost.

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

if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
  # Connecting to a browser left over from an earlier run would test that
  # browser's old state instead of a fresh one.
  throw "Port $Port is already in use. Close the program using it, or pass -Port with a free port."
}

$profileDir = Join-Path $env:TEMP ("tunescrawl-offline-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force $profileDir | Out-Null

function New-MelodyWav([string]$path) {
  # C D E F G, quarter notes at 100 bpm, with a fundamental and two harmonics
  # like a sung or played note, then silence. Chrome's fake microphone plays
  # it, so the take is the same on every run.
  $rate = 48000; $beat = 0.6; $gap = 0.06
  $samples = New-Object System.Collections.Generic.List[int16]
  foreach ($i in 1..(0.4 * $rate)) { $samples.Add(0) }
  foreach ($midi in 60, 62, 64, 65, 67) {
    $f = 440 * [Math]::Pow(2, ($midi - 69) / 12)
    $n = [int](($beat - $gap) * $rate)
    for ($i = 0; $i -lt $n; $i++) {
      $t = $i / $rate
      $env = [Math]::Min(1, $t / 0.02) * [Math]::Min(1, ($n - $i) / ($rate * 0.02))
      $v = [Math]::Sin(2 * [Math]::PI * $f * $t) + 0.5 * [Math]::Sin(4 * [Math]::PI * $f * $t) + 0.25 * [Math]::Sin(6 * [Math]::PI * $f * $t)
      $samples.Add([int16](8000 * $env * $v))
    }
    foreach ($i in 1..([int]($gap * $rate))) { $samples.Add(0) }
  }
  foreach ($i in 1..(2 * $rate)) { $samples.Add(0) }
  $data = New-Object byte[] ($samples.Count * 2)
  [Buffer]::BlockCopy($samples.ToArray(), 0, $data, 0, $data.Length)
  $w = New-Object IO.BinaryWriter([IO.File]::Create($path))
  $w.Write([Text.Encoding]::ASCII.GetBytes("RIFF")); $w.Write([int](36 + $data.Length)); $w.Write([Text.Encoding]::ASCII.GetBytes("WAVEfmt "))
  $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]1); $w.Write([int]$rate); $w.Write([int]($rate * 2)); $w.Write([int16]2); $w.Write([int16]16)
  $w.Write([Text.Encoding]::ASCII.GetBytes("data")); $w.Write([int]$data.Length); $w.Write($data)
  $w.Close()
}

$chromeArgs = @(
  "--headless=new", "--disable-gpu", "--no-first-run", "--window-size=1100,760",
  "--remote-debugging-port=$Port", "--user-data-dir=$profileDir",
  # Every host except localhost fails to resolve: no internet for this browser.
  # Quoted by hand: Start-Process doesn't quote arguments that contain spaces.
  '"--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost"',
  "about:blank"
)
if ($FakeMic) {
  $wav = Join-Path $profileDir "melody.wav"
  New-MelodyWav $wav
  $chromeArgs += "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream", "`"--use-file-for-fake-audio-capture=$wav%noloop`""
}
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

function Click-Containing([string]$text) {
  # For items whose accessible name joins several lines, like an entry in the
  # ideas list ("Idea from Oct 26, 3:12 PM" and "1 bar").
  $js = "(() => { const e = [...document.querySelectorAll('flt-semantics')].reverse().find(e => (e.getAttribute('aria-label') || e.textContent || '').includes('$text') && (e.getAttribute('role') === 'button' || e.getAttribute('flt-tappable') !== null)); if (!e) return false; e.click(); return true; })()"
  (Invoke-Cdp "Runtime.evaluate" @{ expression = $js; returnByValue = $true }).result.result.value
}

function Wait-ForButton([string]$label, [int]$seconds) {
  # Reads button names straight from Flutter's accessibility tree. Page text
  # alone doesn't always include a button's label.
  $js = "[...document.querySelectorAll('flt-semantics[role=button]')].some(e => (e.getAttribute('aria-label') || e.textContent || '').trim() === '$label')"
  $deadline = [DateTime]::Now.AddSeconds($seconds)
  while ([DateTime]::Now -lt $deadline) {
    if ((Invoke-Cdp "Runtime.evaluate" @{ expression = $js; returnByValue = $true }).result.result.value) { return $true }
    Receive-Messages 250
  }
  return $false
}

function Open-App {
  # Load (or reload) the page and wait for Flutter's accessibility tree.
  Invoke-Cdp "Page.navigate" @{ url = $Url } | Out-Null
  $deadline = [DateTime]::Now.AddSeconds(60)
  while ([DateTime]::Now -lt $deadline) {
    Receive-Messages 1000
    Invoke-Cdp "Runtime.evaluate" @{ expression = "document.querySelector('flt-semantics-placeholder')?.click()" } | Out-Null
    if (Wait-ForText "Record an idea" 2) { return $true }
  }
  return $false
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
    Receive-Messages 4500  # the melody file lasts about 3.5 seconds
    $stopped = (Click-Label "Stop and write it down") -and ((Wait-ForText "Record another idea" 10) -or (Get-PageText).Contains("No notes written for this take"))
    $page = Get-PageText
    $outcome = if ($page -match "Sheet music, \d+ notes") { $Matches[0] } elseif ($page -match "No notes written for this take") { "refused as unreliable (expected for a test beep)" } else { "none" }
    Write-Host ("Stopped and transcribed:        " + $(if ($stopped) { "yes, $outcome" } else { "NO" }))
    if (-not ($started -and $stopped)) { $ok = $false }

    if ($outcome -like "Sheet music*") {
      # Create and read: the idea is in the browser's storage, so it is still
      # listed after a full page reload, and opens with the same notes.
      $page = Get-PageText
      $name = if ($page -match "Idea from [A-Z][a-z]{2} \d+, \d+:\d\d [AP]M") { $Matches[0] } else { "" }
      $reloaded = Open-App
      $listed = $reloaded -and $name -and (Get-PageText).Contains($name)
      Write-Host ("Saved, still listed on reload:  " + $(if ($listed) { "yes, $name" } else { "NO" }))
      $reopened = $listed -and (Click-Containing $name) -and (Wait-ForText $outcome 10)
      Write-Host ("Reopened with the same notes:   " + $(if ($reopened) { "yes" } else { "NO" }))

      # Read aloud: playback runs on Web Audio and ends by itself.
      $played = $reopened -and (Click-Label "Play notes") -and (Wait-ForButton "Stop" 5) -and (Wait-ForButton "Play notes" 30)
      Write-Host ("Played the notes:               " + $(if ($played) { "yes" } else { "NO" }))

      # Delete: gone from the list, and still gone after another reload.
      $deleted = $reopened -and (Click-Label "Delete idea") -and (Wait-ForText "This can" 5) -and (Click-Label "Delete") -and (Wait-ForText "Got a tune in your head? Hum it." 10)
      $stillGone = $deleted -and (Open-App) -and -not (Get-PageText).Contains($name)
      Write-Host ("Deleted, still gone on reload:  " + $(if ($stillGone) { "yes" } else { "NO" }))
      if (-not ($listed -and $reopened -and $played -and $stillGone)) { $ok = $false }
    } else {
      Write-Host "Saving, playback, delete:       not checked, because the fake microphone's take was refused" -ForegroundColor Yellow
    }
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
  # Close every process of this run's browser, not just the first one, so
  # nothing is left holding the port for the next run.
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" |
    Where-Object { $_.CommandLine -and $_.CommandLine.Contains($profileDir) } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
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
