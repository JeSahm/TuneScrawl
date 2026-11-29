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
cd flutter_app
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

From `flutter_app/`, with `$env:PUB_CACHE` set as above:

```powershell
..\tools\flutter\bin\flutter.bat test
```

The expected result is `All tests passed!`, with 212 passing and 14 skipped. 13 of the
skipped tests are known bugs and features that aren't built yet. They're kept on
purpose and listed in [docs/test-plan.md](docs/test-plan.md). The 14th waits for
real recordings in `flutter_app/test/fixtures/`.

To run the optional browser tests (Playwright, real microphone path), see
[e2e/README.md](e2e/README.md).

## Where things are

| Path | What it is |
|---|---|
| `flutter_app/lib/` | **The application source.** This is the `src/` folder, see below. |
| `flutter_app/test/` | **The test suite that runs.** |
| `tests/` | Copies of the acceptance tests, grouped by story, so they are easy to find |
| `e2e/` | Browser tests with Playwright |
| `docs/backlog.md` | User stories and acceptance criteria |
| `docs/test-plan.md` | Each MVP acceptance criterion beside its test, and what isn't covered |
| `docs/decisions/` | Architecture and decision records |
| `docs/research/PRD.md` | Product requirements |
| `app/` | The first prototype in plain JavaScript, replaced by the Flutter app |

The source and tests are in `flutter_app/` instead of `src/` and `tests/` because
Flutter only builds and runs a project from its own folder. See
[docs/decisions/04-folder-layout.md](docs/decisions/04-folder-layout.md).

More detail on the Flutter setup is in [flutter_app/README.md](flutter_app/README.md).
