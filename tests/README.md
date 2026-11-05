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

## Story 4: break the result into small, low-effort next steps

| File | What it is | Live copy |
|---|---|---|
| [story4_steps_test.dart](story4_steps_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/stories/story4_steps_test.dart` |

**Learn it in steps** splits a tune into steps of 2 bars. Each step shows only its
own bars, one instruction, **Play this part**, and **I've got it**, which ticks the
step and moves on to the next one. Progress is saved with the tune, so reopening it
later, even after a restart, lands on the same step.

| Criterion | Tests |
|---|---|
| View as short segments | An 8-bar tune shows one 2-bar step; **Show whole tune** brings back all 8 bars |
| One clear next step per segment | A step names its bars and gives one instruction; **Play this part** plays only those bars, from their start |
| Done, then the next surfaces | **I've got it** ticks the step and shows the next one; finishing every step says so and offers **Start over** |
| *(Negative)* Resume after days away | After a restart, the tune reopens at the step left off on, with earlier steps still ticked |

## Story 5: never lose an idea to an interruption

| File | What it is | Live copy |
|---|---|---|
| [story5_drafts_test.dart](story5_drafts_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/stories/story5_drafts_test.dart` |

While you record, the take is saved to this browser as a draft. That happens once a
second, and again the moment the tab is hidden or closed. On the next launch, a
leftover draft is transcribed and saved as an idea marked **Interrupted**. You can
**Keep recording** to carry on, or **Keep as it is**. In these tests, an
interruption is a new app started over the same stores while the old one was still
recording.

| Criterion | Tests |
|---|---|
| Saved as a draft with no action | The take is saved every second; hiding the app saves every frame heard so far |
| Draft visible and resumable | It comes back marked Interrupted, in the list and on the idea; **Keep recording** adds to it and clears the mark; a take being added to an idea comes back on that idea; a take cut off before any notes says there was nothing to keep |
| A finished session persists | After stop, no draft is left, and a restart shows the idea unchanged |
| *(Negative)* Auto-save fails | A warning appears while recording; on reopening, the app says the idea was lost, or that saving stopped part-way and only the start was kept |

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
