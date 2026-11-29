# Real recordings for Story 3

Put pairs of WAV files here to test transcription against real audio:

- `NAME.sung.wav`: the melody sung or hummed
- `NAME.played.wav`: the same melody played on an instrument

`tests/transcription/recordings_test.dart` checks that each pair gives the same notes
(allowing an octave apart). Until a pair exists, that test is skipped.

Keep each file short (5 to 15 seconds), mono, at 44.1 or 48 kHz, as 16-bit PCM or
32-bit float.
