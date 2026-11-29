# TuneScrawl test plan

The MVP slice is **Story 1** (capture an idea and see it as sheet music) and
**Story 2** (transcribe immediately, with no third party). The acceptance criteria
are in [backlog.md](backlog.md). The tests were written from those criteria, not
from the code.

Test files are in `tests/` unless the path starts with `e2e/`.

## How to run it

From the repo root: `powershell -ExecutionPolicy Bypass -File tests\run.ps1`, as in the root README.
On 2026-11-29 the result was **212 passed, 14 skipped, 0 failed**, and
`flutter analyze` reported no issues.

## Story 1: capture an idea and see it as sheet music immediately

| Acceptance criterion | Covered by |
|---|---|
| Opening the app and humming or playing gives sheet music, with no setup | `ui/home_screen_test.dart`: *opens ready to record, with no setup and no instrument choice*, *one tap starts listening straight away* and *a sung take is written out as sheet music*. In a real browser through the microphone path: `e2e/tests/mic-sung.spec.mjs` and `mic-played.spec.mjs` |
| The transcription is saved automatically | `crud/crud_test.dart`: *the new tune is saved and survives a restart*. In a real browser: `e2e/tests/library.spec.mjs` (still listed after a full reload) |
| The user can find and reopen it later | `crud/crud_test.dart`: *a saved tune can be reopened*. `library/tune_store_test.dart`: *ideas load newest first* and *a saved tune loads back with every note, name and date intact* |
| *(Negative)* An interrupted recording is recovered as a draft, or the user is told it wasn't saved | `stories/story5_drafts_test.dart`: *hiding or closing the app saves everything heard so far*, *the take comes back as an idea marked Interrupted*, and the group *when auto-save itself fails, the user is told*. `ui/home_screen_test.dart`: *if saving fails, the app says the idea is not saved* |

## Story 2: transcribe immediately, with no third party in the loop

| Acceptance criterion | Covered by |
|---|---|
| The transcription is ready in the same session, with no wait and no third party | `ui/home_screen_test.dart`: *a sung take is written out as sheet music*, with notation on screen as soon as recording stops. `architecture/no_network_test.dart`: the app contains no networking code, so no outside service can be involved |
| A recipient can view standard notation from the shared file alone | `library/exports_test.dart`: PDF and MIDI are complete, standalone files, and the PDF *prints standard notation only*. `ui/aero_gui_test.dart`: *MIDI and PDF export save files named after the idea*. In a real browser: `e2e/tests/exports.spec.mjs` |
| The shared file faithfully represents the recorded melody | `library/exports_test.dart`: MIDI *sounds exactly the written notes*. `transcription/transcriber_test.dart`: every pitch, the rhythm and the tempo are right, played and sung. `e2e/tests/exports.spec.mjs`: the exported files hold the recorded pitches in order |
| *(Negative)* If transcription fails, the user is told, not shown a blank or partial result | `crud/crud_test.dart`: *an unreadable take is refused, not shown as notes*. `ui/home_screen_test.dart`: *a chord is refused with a clear message instead of wrong notes*. `transcription/transcriber_test.dart`: chords, noise and near-silence are flagged. `e2e/tests/mic-noise.spec.mjs`: noise writes no notes and says why |

## The flow that would be worst to ship broken

That flow is recording an idea and having it saved. To prove the tests can catch it
breaking, `JsonTuneStore.save` in `src/lib/library/tune_store.dart` was changed on
purpose so that it quietly dropped the new tune. **33 tests failed**, across create,
read, update, restart and drafts. The change was then reverted, and the suite went
green again.

## What isn't covered, and why

- **"Times out" (Story 2, negative case).** Transcription runs on the device, in the
  same step as stopping the recording, and it has no network call that could time
  out. Only failure is tested.
- **Sharing by link (Story 2).** The app shares by file (PDF, MIDI or MusicXML), not
  by link, because it has no server. The tests cover the files.
- **Real human recordings.** The Dart tests use synthesized voices and instruments,
  with vibrato, drift, breath and noise, so they need no microphone and always give
  the same result. `transcription/recordings_test.dart` is skipped until real
  recordings are added to `tests/fixtures/`.
- **Browsers other than Chrome.** These are not tested.

### Known gaps: tests that are skipped on purpose

These tests were written from the acceptance criteria and fail against the current
code. They're kept and skipped, with the reason given in the code, so the gaps stay
visible. To see one fail, remove its `skip:`.

**Story 3 (Must, outside the MVP slice).** All in `stories/story3_acceptance_test.dart`.

| Bug | Skipped tests |
|---|---|
| A quick repeated piano note is merged into one | AC1 *Ode to Joy: played and sung*, AC1 *a low voice*, AC2 *piano*, AC3 *Ode to Joy: the exported scores match* |
| A slow violin bow attack adds an extra first note | AC2 *violin*, AC2 *switching instruments between takes*, AC3 *violin and humming* |
| Two instruments at once are transcribed instead of refused | AC4 *two instruments playing different lines at once*, AC4 *two instruments at once: the app asks for a single, clear source* |

**CRUD extras (not in the backlog).** All in `crud/crud_scenarios_test.dart`. These
are not built: copying a tune, deleting several tunes at once, and undoing a delete.
There is also no auto-save switch, because auto save is always on.
