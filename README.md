# TuneScrawl

Hum, sing or play a tune and see it as sheet music. TuneScrawl runs in Chrome and
works fully offline: it needs no account, no server and no API keys.

## How to run it

**What the machine needs:** Windows, Git, Google Chrome and PowerShell. Admin
rights are not needed, and nothing is installed system-wide. The first setup needs
an internet connection to download Flutter.

There are no secrets to set up. `.env.example` is there to confirm that.

In PowerShell, from the repo root (`TuneScrawl/`):

```powershell
# 1. One-time setup: download Flutter 3.47.6 into tools/ (git-ignored)
git clone -b 3.47.6 --depth 1 https://github.com/flutter/flutter.git tools\flutter
$env:PUB_CACHE = "$PWD\tools\pub-cache"
tools\flutter\bin\flutter.bat --version    # the first run downloads Dart and the web engine

# 2. Start the app
cd src
..\tools\flutter\bin\flutter.bat run -d chrome --web-port 8080 --no-web-resources-cdn
```

Chrome opens the app at **http://localhost:8080**. The first launch takes 20 to 40
seconds to compile. To use it:

1. Click the record button and allow the microphone.
2. Hum or play a short melody, then click stop. The notes appear on the staff.
3. The idea is saved automatically. Reload the page and it is still in the list.
4. Use **Play notes** to hear it, or export it as MIDI or PDF to share it.

In a new PowerShell window, set `$env:PUB_CACHE` again before running Flutter.

## How to test it

From the repo root, after step 1 above:

```powershell
powershell -ExecutionPolicy Bypass -File tests\run.ps1
```

This runs the whole suite in `tests/`, then the analyzer on the tests and the app.
The expected result is `All tests passed!`, with 212 passing and 14 skipped, and
`No issues found!` twice. 13 of the skipped tests are known bugs and features that
aren't built yet. They're kept on purpose and listed in
[docs/test-plan.md](docs/test-plan.md). The 14th waits for real recordings in
`tests/fixtures/`.

To run the optional browser tests (Playwright, real microphone path), see
[e2e/README.md](e2e/README.md).

## Where things are

| Path | What it is |
|---|---|
| `src/` | **The application**, a Flutter web app. The code is in `src/lib/` |
| `tests/` | **The test suite**: unit, widget and golden-image tests, grouped by story and area |
| `e2e/` | Browser tests with Playwright |
| `docs/backlog.md` | User stories and acceptance criteria |
| `docs/test-plan.md` | Each MVP acceptance criterion beside its test, and what isn't covered |
| `docs/decisions/` | Architecture and decision records |
| `docs/research/PRD.md` | Product requirements |
| `app/` | The first prototype in plain JavaScript, replaced by the Flutter app |

`tests/` is a small Dart package of its own that depends on the app in `src/`. That
lets the suite live beside the app instead of inside it. See
[docs/decisions/04-folder-layout.md](docs/decisions/04-folder-layout.md).

More detail on the Flutter setup is in [src/README.md](src/README.md).
