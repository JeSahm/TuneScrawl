# TuneScrawl (Flutter)

Hum or play a tune and see it as sheet music. This is the Flutter version of the
prototype in `../app/`.

## Running this project

### What was installed

- **Flutter 3.47.6** (stable, framework revision `5fc346839b`) with Dart 3.13.5, at
  `../tools/flutter`. It is project-local, git-ignored, and not on PATH.
- **Package cache** at `../tools/pub-cache`. It is project-local and git-ignored.
- **Usage analytics turned off** for Flutter and Dart (`flutter config --no-analytics`,
  `dart --disable-analytics`). This is a setting for the Windows user account, not
  for the project.
- Nothing is installed system-wide.

### What a machine needs

- Windows, Git, and Chrome. Admin rights are not needed.
- An internet connection for first-time setup only. The app itself runs fully
  offline: its rendering engine and fonts are bundled, and it calls no web APIs.
- The SDK in `tools/flutter`, which is not committed. On a fresh clone, run this
  from the repo root (`TuneScrawl/`) in PowerShell:

  ```powershell
  # Only the parts a web app needs (about 115 MB, not 700 MB): no history and no
  # engine source. Keep dev/ and examples/: flutter analyze lists them.
  git -c core.longpaths=true clone -b 3.47.6 --depth 1 --filter=blob:none --sparse https://github.com/flutter/flutter.git tools\flutter
  git -C tools\flutter config core.longpaths true
  git -C tools\flutter sparse-checkout set --no-cone '/*' '!/engine/src/'
  $env:PUB_CACHE = "$PWD\tools\pub-cache"
  tools\flutter\bin\flutter.bat --version   # first run downloads Dart and the web engine
  ```

### Start it

From `src/` in PowerShell:

```powershell
$env:PUB_CACHE = "..\tools\pub-cache"
..\tools\flutter\bin\flutter.bat run -d chrome --web-port 8080 --no-web-resources-cdn
```

Chrome opens the app at **http://localhost:8080**. The first launch takes 20 to 40
seconds to compile. In the terminal, press `r` to hot reload after editing the code
in `lib/`, and `q` to quit. `--no-web-resources-cdn` serves Flutter's rendering engine
from the app's own files instead of Google's servers.

To try the app as users get it, add `--release --wasm`. That compiles to optimized
WebAssembly (the skwasm renderer), which starts and draws faster, but has no hot
reload. `flutter run` sends the cross-origin isolation headers that let skwasm use
several threads, and so does `../e2e/serve.mjs`. Any other server should send
`Cross-Origin-Opener-Policy: same-origin` and
`Cross-Origin-Embedder-Policy: require-corp`, or skwasm falls back to one thread.

### Check it

From `src/` in PowerShell, with `$env:PUB_CACHE = "..\tools\pub-cache"`:

```powershell
# Unit, widget and golden-image tests, all offline. They live in ../tests/
powershell -ExecutionPolicy Bypass -File ..\tests\run.ps1

# Static analysis, then a release build with nothing loaded from a CDN
..\tools\flutter\bin\flutter.bat analyze
..\tools\flutter\bin\flutter.bat build web --release --wasm --no-web-resources-cdn

# With the app running at localhost:8080 (see Start it), prove it boots and
# records with every outside host blocked
powershell -ExecutionPolicy Bypass -File tool\verify_offline.ps1 -FakeMic
```

`../tests/architecture/no_network_test.dart` fails the tests if networking code or a
networking package is ever added. Real recordings can be added to `../tests/fixtures/`
(see the README there).

## Other platforms (not set up yet)

| Target  | Add the platform                        | System-wide install needed                                  |
|---------|-----------------------------------------|-------------------------------------------------------------|
| Windows | `flutter create --platforms windows .`  | Visual Studio 2022, "Desktop development with C++" workload |
| Android | `flutter create --platforms android .`  | Android Studio and the Android SDK                          |
