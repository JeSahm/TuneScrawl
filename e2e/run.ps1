<#
.SYNOPSIS
  Runs TuneScrawl's Playwright tests in the installed Chrome.

.DESCRIPTION
  Uses the project-local Node in tools\node, so nothing needs to be on PATH.
  With -Build, rebuilds the web app first (about 90 seconds); otherwise the
  tests run against the last build in flutter_app\build\web.
  Any other arguments go straight to Playwright.

.EXAMPLE
  powershell -File e2e\run.ps1 -Build
.EXAMPLE
  powershell -File e2e\run.ps1 tests\exports.spec.mjs --headed
#>
param([switch]$Build, [Parameter(ValueFromRemainingArguments)] [string[]]$Rest)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$node = Join-Path $root "tools\node"
if (-not (Test-Path "$node\node.exe")) { throw "No Node at $node. See e2e\README.md for the one-time setup." }
$env:Path = "$node;$env:Path"
$env:npm_config_update_notifier = "false"

if ($Build) {
  $env:PUB_CACHE = Join-Path $root "tools\pub-cache"
  Push-Location (Join-Path $root "flutter_app")
  try { & (Join-Path $root "tools\flutter\bin\flutter.bat") build web --release --no-web-resources-cdn --no-wasm-dry-run }
  finally { Pop-Location }
  if ($LASTEXITCODE) { exit $LASTEXITCODE }
}

Push-Location $PSScriptRoot
try { & "$node\npx.cmd" playwright test @Rest; exit $LASTEXITCODE }
finally { Pop-Location }
