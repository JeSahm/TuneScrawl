# Runs the TuneScrawl test suite, then the analyzer on the tests and the app.
# From the repo root:   powershell -ExecutionPolicy Bypass -File tests\run.ps1
# Needs the Flutter SDK in tools\flutter (see "How to run it" in README.md).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$flutter = Join-Path $root 'tools\flutter\bin\flutter.bat'
if (-not (Test-Path $flutter)) {
  throw "Flutter not found at $flutter. Do step 1 of 'How to run it' in README.md first."
}
$env:PUB_CACHE = Join-Path $root 'tools\pub-cache'

Push-Location $PSScriptRoot
try {
  & $flutter pub get
  if ($LASTEXITCODE) { exit $LASTEXITCODE }
  & $flutter test .
  if ($LASTEXITCODE) { exit $LASTEXITCODE }
  & $flutter analyze
  if ($LASTEXITCODE) { exit $LASTEXITCODE }
} finally { Pop-Location }

Push-Location (Join-Path $root 'src')
try {
  & $flutter analyze
  exit $LASTEXITCODE
} finally { Pop-Location }
