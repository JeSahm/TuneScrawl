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

To run all the tests, from `flutter_app/` in PowerShell:

```powershell
$env:PUB_CACHE = "..\tools\pub-cache"
..\tools\flutter\bin\flutter.bat test
```
