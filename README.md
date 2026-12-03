# TuneScrawl

Hum, sing or play a tune and see it as sheet music. TuneScrawl runs in Chrome and
works fully offline: it needs no account, no server and no API keys.

Follow these steps in order. They are for Windows and use PowerShell.

## 1. What to install first

| Tool | Version | How to get it |
|---|---|---|
| Windows | 10 or 11 | |
| Windows PowerShell | 5.1 (comes with Windows) | Already installed |
| Git | 2.40 or newer (tested with 2.55) | [git-scm.com/download/win](https://git-scm.com/download/win), default options |
| Google Chrome | Current version (tested with 158) | [google.com/chrome](https://www.google.com/chrome/) |
| Flutter SDK | **Exactly 3.47.6** (includes Dart 3.13.5) | Downloaded into the project in step 2. Don't install it yourself. |

You also need a microphone, about 1.5 GB of free disk space, and an internet
connection for the first setup. Admin rights are not needed, and nothing is
installed system-wide. To check Git, run `git --version` in PowerShell.

The repository is private. Ask the owner to add you as a collaborator on GitHub,
and accept the invitation before step 2.

## 2. Get the code

Open **PowerShell** (Start menu, type "PowerShell") and run:

```powershell
cd $HOME
git clone https://github.com/JeSahm/TuneScrawl.git
cd TuneScrawl
```

The first time, Git opens a browser window so you can sign in to GitHub.

Then download the pinned Flutter version into `tools\` inside the project. That
folder is git-ignored.

```powershell
git -c core.longpaths=true clone -b 3.47.6 --depth 1 --filter=blob:none --sparse https://github.com/flutter/flutter.git tools\flutter
git -C tools\flutter config core.longpaths true
git -C tools\flutter sparse-checkout set --no-cone '/*' '!/engine/src/'
$env:PUB_CACHE = "$PWD\tools\pub-cache"
tools\flutter\bin\flutter.bat --version
```

The first three commands download only the parts of Flutter a web app needs:
about 115 MB instead of 700 MB. They skip Flutter's history and its engine source
code. `core.longpaths` is needed because some of Flutter's file paths are longer
than Windows allows by default. The last command downloads Dart and the
web engine, so it takes a few minutes. It is done when it prints `Flutter 3.47.6`.

## 3. Secrets

**None.** TuneScrawl uses no API keys, passwords, tokens or `.env` file. It runs
in the browser and calls no outside services.
`tests/architecture/no_network_test.dart` checks this. [.env.example](.env.example)
is in the repo to confirm it.

The only environment variable is `PUB_CACHE`, which isn't secret. It points
Flutter's package cache at `tools\pub-cache` inside the project. Set it in every
new PowerShell window before you run Flutter:

```powershell
$env:PUB_CACHE = "$HOME\TuneScrawl\tools\pub-cache"
```

## 4. Start the app

From the `TuneScrawl` folder, with `PUB_CACHE` set:

```powershell
cd src
..\tools\flutter\bin\flutter.bat run -d chrome --release --wasm --web-port 8080 --no-web-resources-cdn
```

Then open **http://localhost:8080**. Chrome usually opens it for you. Each launch
takes about a minute to compile. Leave the PowerShell window open while you use the
app. To stop it, click that window and press `q`.

`--release --wasm` builds the finished, optimized app as WebAssembly, which starts
and draws faster than a development build. Browsers without WebAssembly support
get a JavaScript version automatically. If you're changing the code, leave out
`--release --wasm` to get hot reload instead (see [src/README.md](src/README.md)).

To use it:

1. Click the record button and allow the microphone when Chrome asks.
2. Hum or play a short melody, then click stop. The notes appear on the staff.
3. The idea is saved automatically. Reload the page and it is still in the list.
4. Use **Play notes** to hear it, or export it as MIDI or PDF to share it.

To get the latest version later, run `git pull` in the `TuneScrawl` folder before
starting the app.

### If something goes wrong

| Problem | Fix |
|---|---|
| `git clone` says "Repository not found" | You don't have access yet, or you signed in to a different GitHub account. Accept the collaborator invite, then try again. |
| `flutter.bat is not recognized` | You're in the wrong folder. Commands that start with `..\tools` must be run from `TuneScrawl\src`. |
| Flutter downloads packages again, or can't find them | You're in a new PowerShell window. Set `PUB_CACHE` again (step 3). |
| "Port 8080 is in use" | Change `--web-port 8080` to `--web-port 8081` and open http://localhost:8081 instead. |
| Recording does nothing | Chrome blocked the microphone. Click the icon left of the address bar, allow **Microphone**, and reload. Check that Windows privacy settings let apps use the microphone. |

## 5. Run the tests

From the `TuneScrawl` folder (the script sets `PUB_CACHE` for you):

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
[e2e/README.md](e2e/README.md). They are the only part of the project that needs
Node.js, so skip that setup (about 170 MB) if you only want to use the app or run the
tests above.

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
