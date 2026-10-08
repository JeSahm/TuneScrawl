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
- An internet connection for first-time setup. While it runs, the app also downloads
  its rendering engine and default font from Google (`gstatic.com`).
- The SDK in `tools/flutter`, which is not committed. On a fresh clone, run this
  from the repo root (`TuneScrawl/`) in PowerShell:

  ```powershell
  git clone -b 3.47.6 --depth 1 https://github.com/flutter/flutter.git tools\flutter
  $env:PUB_CACHE = "$PWD\tools\pub-cache"
  tools\flutter\bin\flutter.bat --version   # first run downloads Dart and the web engine
  ```

### Start it

From `flutter_app/` in PowerShell:

```powershell
$env:PUB_CACHE = "..\tools\pub-cache"
..\tools\flutter\bin\flutter.bat run -d chrome --web-port 8080
```

Chrome opens the app at **http://localhost:8080**. The first launch takes 20 to 40
seconds to compile. In the terminal, press `r` to hot reload after editing
`lib/main.dart`, and `q` to quit.

## Other platforms (not set up yet)

| Target  | Add the platform                        | System-wide install needed                                  |
|---------|-----------------------------------------|-------------------------------------------------------------|
| Windows | `flutter create --platforms windows .`  | Visual Studio 2022, "Desktop development with C++" workload |
| Android | `flutter create --platforms android .`  | Android Studio and the Android SDK                          |
