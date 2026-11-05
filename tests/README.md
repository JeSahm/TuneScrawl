# Tests

Copies of the test evidence, kept here so it's easy to find. The live tests are in
`flutter_app/test/`, because Flutter only runs tests from inside the app. If the two
ever differ, the copy in `flutter_app/test/` is the one that runs.

## Story 3: accurate transcription from voice or instrument

| File | What it is | Live copy |
|---|---|---|
| [story3_transcriber_test.dart](story3_transcriber_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/transcription/transcriber_test.dart` |
| [story3_sung_twinkle.png](story3_sung_twinkle.png) | The golden image: a sung "Twinkle, Twinkle" transcribed and rendered by the app | `flutter_app/test/ui/goldens/sung_twinkle.png` |

The test generates its audio in code: the same melody played on a plucked,
piano-like tone and sung with vibrato, drift and breath noise. It needs no
microphone, no recordings and no internet.

## CRUD: create, read, update and delete a tune

[crud_test.dart](crud_test.dart) is a copy of
`flutter_app/test/crud/crud_test.dart`. Each test opens with its evidence: the CRUD
definition it checks, the backlog requirement it traces to, the code under test, and
why the assertion proves the claim.

| Verb | Definition | Status | Tests |
|---|---|---|---|
| C | The user creates a new file for a new tune | Covered | Recording creates a new tune; a second recording starts a separate one; the tune is saved automatically and survives a restart |
| R | The user reads the tune, or the machine plays it | Covered | The notes read back as sung (golden image); an unreadable take is refused, not shown as notes; a saved tune reopens; playback sounds exactly the written notes and lengths |
| U | The user adds music or edits what was written | Covered | Adding a take keeps the original notes; raising one note changes only that note; renaming survives a restart |
| D | The user deletes a section or a whole tune | Covered | Deleting a bar removes only its notes; deleting a tune removes it, and it stays gone after a restart |

All 12 tests pass. In these tests a "restart" is a brand-new app reading the same
store, and playback is checked against what the app hands the player, so they need no
browser and no sound.

The browser itself is checked by `flutter_app/tool/verify_offline.ps1 -FakeMic`. With
every outside host blocked, it feeds a 5-note melody to Chrome's fake microphone,
then checks that the tune is saved across a real page reload, reopens, plays, and is
deleted for good.

Ideas are stored in the browser's local storage on this computer. Clearing the
browser's site data erases them. The original audio isn't kept, only the notes.

To run all the tests, from `flutter_app/` in PowerShell:

```powershell
$env:PUB_CACHE = "..\tools\pub-cache"
..\tools\flutter\bin\flutter.bat test
```
