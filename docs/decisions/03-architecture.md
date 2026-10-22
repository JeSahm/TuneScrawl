# TuneScrawl architecture

Based on `flutter_app/README.md` and the screenshots in `docs/snapshots/`. Empty
sections are ones those sources don't cover yet.

## Overview

You hum or play a tune, and TuneScrawl shows it as sheet music. `flutter_app/` is the
Flutter version of the prototype in `app/`.

## Goals and non-goals

**Goals:** The app runs fully offline without using any web API.

**Non-goals:** None.

## System context

The app runs in Chrome and needs nothing outside the machine: its rendering engine
and fonts are bundled, and it calls no web APIs. Setup needs an internet connection,
since the Flutter SDK is cloned from GitHub.

## Technology stack

Flutter 3.47.6 (stable) and Dart 3.13.5, targeting the web. Development happens on
Windows with Git and Chrome.

## Components

- `flutter_app/lib/main.dart` is the app's entry point.
- `tools/flutter` holds the Flutter SDK. It stays inside the project, is git-ignored,
  and isn't on PATH.
- `tools/pub-cache` holds downloaded packages. It is also project-local and
  git-ignored.

## User interface

There's a header with the app name and a light/dark toggle, a "Your ideas" list (a
sidebar on desktop, below the main area on phones), and a main area with a staff and
the recording controls.

- **Empty:** "Got a tune in your head? Hum it." above a blank staff and a record
  button.
- **Recording:** a line traces your pitch across the staff, a timer counts up, and
  "Draft saved" updates as you go. There are stop and pause buttons.
- **Paused:** the timer holds, and the message says everything so far is saved.
- **Viewing an idea:** the notation, with letter names under each note, plus the
  idea's details and buttons to play the notes, play the recording, or delete it.
- **Recovered draft:** a notice offers to open or discard an unfinished recording,
  and the list marks it "Interrupted".

## Key flows

### Record a tune

1. The user taps record.
2. The application captures microphone audio.
3. The application detects pitch.
4. The application saves as it goes.
5. The stop button stops recording and transcribes.
6. The pause button stops recording and transcribes.

### Load a saved draft

1. The user selects a previous saved draft.
2. The app loads the saved draft.

## Data model and storage

Each idea shows a title, when it was recorded, its length, how many notes it has, a
rough tempo, its notes, whether it's saved, and a small note-shape thumbnail in the
list. The "Play recording" button implies the audio is kept too.

## Platforms and deployment

Web is the only platform set up so far, and it runs at http://localhost:8080. Windows
desktop would need Visual Studio 2022's C++ tools, and Android would need Android
Studio. Both are system-wide installs, and neither is set up yet.

## Development setup

On a fresh clone, from the repo root in PowerShell:

```powershell
git clone -b 3.47.6 --depth 1 https://github.com/flutter/flutter.git tools\flutter
$env:PUB_CACHE = "$PWD\tools\pub-cache"
tools\flutter\bin\flutter.bat --version
```

Then, from `flutter_app/`:

```powershell
$env:PUB_CACHE = "..\tools\pub-cache"
..\tools\flutter\bin\flutter.bat run -d chrome --web-port 8080 --no-web-resources-cdn
```

The first launch takes 20 to 40 seconds. Press `r` to hot reload and `q` to quit. You
don't need admin rights.

## Security and privacy

Flutter and Dart usage analytics are turned off for the Windows user account. The app
makes no requests outside the machine, and microphone audio is analysed in the
browser and never sent anywhere.

## Testing

Sing sections of memorized sheet music into the microphone, allow the application to
transcribe, then check the result against the written sheet music. Use the playback
feature to double-check by ear.

## Architectural decisions

The Flutter SDK and package cache live inside the project rather than being installed
system-wide, and neither is committed. The Flutter version is pinned to 3.47.6.
