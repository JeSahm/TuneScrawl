# Tests

Copies of the test evidence, kept here so it's easy to find. The live tests are in
`flutter_app/test/`, because Flutter only runs tests from inside the app. If the two
ever differ, the copy in `flutter_app/test/` is the one that runs.

## Story 3: accurate transcription from voice or instrument

| File | What it is | Live copy |
|---|---|---|
| [story3_transcriber_test.dart](story3_transcriber_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/transcription/transcriber_test.dart` |
| [story3_sung_twinkle.png](story3_sung_twinkle.png) | The golden image: a sung "Twinkle, Twinkle" transcribed and rendered by the app | `flutter_app/test/ui/goldens/sung_twinkle.png` |
| [story3_acceptance_test.dart](story3_acceptance_test.dart) | Stricter acceptance tests with new tunes, tempos and instruments. 9 are skipped as known bugs, see `docs/test-plan.md` | `flutter_app/test/stories/story3_acceptance_test.dart` |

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

## Story 6: trustworthy, self-verifiable accuracy

| File | What it is | Live copy |
|---|---|---|
| [story6_confidence_test.dart](story6_confidence_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/stories/story6_confidence_test.dart` |

Every note gets a confidence score, which is the lowest of four checks:

- whether it sat between two semitones;
- how much its pitch wobbled;
- how clearly pitched the sound was;
- how well the gaps either side of it fit the beat.

A bar is marked **check** when any of its notes scores below 0.6. A line under the
title gives the overall verdict: sure, mostly sure, or not sure. A note you've set by
hand counts as certain.

The thresholds were set against the synthetic voices:

- Clean takes in 6 different voices score fully sure.
- A bar sung 30 cents off isn't flagged, because that's within normal drift.
- A bar sung 40 or 50 cents off is flagged.
- A take with every note 50 cents off is refused.

| Criterion | Tests |
|---|---|
| A confidence indicator, overall and per bar | A clear take is sure of every bar, and the idea says so |
| A low-confidence bar is flagged | Only the bar sung a quarter tone off is flagged; the staff shades it, the text names it, and fixing its notes by hand clears the flag |
| Playback matches the notation | Every pitch and length played is the one written |
| *(Negative)* Too poor to trust | A take of mostly unclear notes is refused, the app asks for a re-record, and nothing is saved |

## Story 7: understandable without formal training

| File | What it is | Live copy |
|---|---|---|
| [story7_plain_language_test.dart](story7_plain_language_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/stories/story7_plain_language_test.dart` |

Music words on screen ("bars", "beats a minute", "check") have a dotted underline.
One tap shows what they mean. Tapping any symbol on the staff, such as the clef, a
note, a rest or a sharp, explains it in plain words. Bars are numbered. **Export
sheet music** saves a standard MusicXML file, which MuseScore, Finale, Sibelius and
Dorico all open, with none of TuneScrawl's on-screen extras in it.

| Criterion | Tests |
|---|---|
| A plain-language tooltip on one tap | "beats a minute" and "bars" explain themselves; every marked term has an entry; tapping the clef, a quarter note and a half note explains each; every symbol a tap can land on has an entry |
| Basic structure from visual cues | Bars are numbered, and a step shows its real bar numbers |
| An export is standard, unmodified notation | The file is MusicXML 4.0 with exactly the tune's notes, clef and bars; no letter names, flags or anything else from the screen; a blocked download is reported |
| *(Negative)* No explanation available | A term without an entry says "TuneScrawl doesn't have an explanation for this yet." |

## Story 8: a free or low-cost alternative

| File | What it is | Live copy |
|---|---|---|
| [story8_free_plan_test.dart](story8_free_plan_test.dart) | The acceptance test, with one group per acceptance criterion in `docs/backlog.md` | `flutter_app/test/stories/story8_free_plan_test.dart` |

The free plan is a **demo**. Its limit of 20 new ideas a month and its "TuneScrawl
Plus, $3 a month" price are placeholders in `flutter_app/lib/library/plan.dart`, and
there is no way to pay. Only starting a new idea is ever limited. Opening, playing,
editing, exporting, adding to an idea and recovering an interrupted recording are
always free.

| Criterion | Tests |
|---|---|
| No payment to see the sheet music | A take becomes notation with no price or plan name anywhere on screen |
| Repeated use stays low cost | Every idea up to the limit is free; ideas from earlier months don't count |
| The upsell is kept apart from the core | At the limit, an idea still opens, plays, exports, is edited and grows; the plan line sits below the list of ideas; an interrupted take is still recovered |
| *(Negative)* At the limit | Pressing record states the limit, when it resets and the price, says Plus is a demo, and records nothing |

## Aero GUI

| File | What it is | Live copy |
|---|---|---|
| [aero_gui_test.dart](aero_gui_test.dart) | What each part of the Aero design does | `flutter_app/test/ui/aero_gui_test.dart` |
| [aero_exports_test.dart](aero_exports_test.dart) | The MIDI and PDF files, the key and the tempo | `flutter_app/test/library/exports_test.dart` |

The app follows the Aero mock-up ([docs/design/tunescrawl-ui.html](../docs/design/tunescrawl-ui.html)): a sky backdrop, a glass
window, glossy buttons and a red record orb. The mock-up's sample data and timers
are replaced with the real thing:

| Part of the design | What drives it | Tests |
|---|---|---|
| Notes appearing while recording, newest in green | The take so far, transcribed every second | The notes sung so far are on the staff before stop, with the G being sung lit |
| "Now hearing" readout and tuner | The latest pitch from the microphone | It names the note heard (G4) and how many cents off it is |
| Level meter | The take's loudness, live, then the whole take once finished | It moves while recording |
| Tempo stepper | Changes the tune's tempo, saved, for playback and export | 100 → 108 → 104; playback follows |
| Key | Found from the notes (Krumhansl–Kessler), with "major" or "minor" explained on a tap | Twinkle is C major; a tune circling A is A minor |
| Export: MusicXML, MIDI, PDF | Written in the app; no packages, nothing sent anywhere | MIDI is a valid single-track file of exactly the notes and tempo; the PDF's cross-references are valid, it runs onto numbered pages, and it holds standard notation only |
| Playhead | The note playback is on | It lights at the sounding note |
| Idea cards | A small staff of each idea's notes | The card's staff holds the tune's pitches |
| Status bar | Microphone ready, listening, or a problem; the free plan's count | "Microphone ready", then "Listening" |

Two things differ from the mock-up. The window has no minimise, maximise or close
buttons, because a web page can't do any of those to itself. And the fonts are the
bundled Roboto (Light, Regular, Medium, Bold) rather than Open Sans and Noto Music
from Google Fonts, so the app still contacts no server; the clef is drawn as a
shape, as before.

## CRUD: create, read, update and delete a tune

[crud_test.dart](crud_test.dart) is a copy of
`flutter_app/test/crud/crud_test.dart`. [crud_scenarios_test.dart](crud_scenarios_test.dart)
is a copy of `flutter_app/test/crud/crud_scenarios_test.dart`, with extra scenarios.
4 of those are skipped because the feature isn't built, see `docs/test-plan.md`. Each test opens with its evidence: the CRUD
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
