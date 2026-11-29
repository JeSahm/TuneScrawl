# 04: The app moves to `src/`, the tests to `tests/`

**Date:** 2026-11-29

## Context

CP-M4 asks for the app in `src/` and the test suite in `tests/`. Until now, the
Flutter app was in `flutter_app/`, with its tests in `flutter_app/test/`, which is
where Flutter expects them. `tests/` only held copies of the acceptance tests, and
those copies couldn't run.

## Decision

- `flutter_app/` is renamed to `src/`. Nothing inside it changed, and the paths in
  `e2e/`, `src/tool/` and the docs were updated.
- The suite moves out of the app, from `flutter_app/test/` to `tests/`, replacing the
  copies. `tests/` becomes a small package (`tests/pubspec.yaml`) that depends on
  the app with `path: ../src`. Its imports (`package:tunescrawl/...`) work unchanged,
  and `flutter test .` and `flutter analyze` both run from `tests/`.
- `tests/run.ps1` runs the suite and the analyzer in one command, from the repo root.

Only three things in the tests changed:
- The no-network test reads `../src/lib`, `../src/pubspec.yaml` and `../src/web`.
- Fonts are loaded as the app package's assets (`packages/tunescrawl/assets/...`).
- Recordings are read from `tests/fixtures/`.

## Rejected options

- **Keep everything in `flutter_app/` and explain it in the README.** This was the
  first choice, made earlier the same day, because it was lower risk. It didn't meet
  the assignment as written. Once a trial run showed the whole suite passing from
  outside the app, the move was cheap.
- **Point `flutter test` at `../tests` from inside `src/`.** The tests ran, but the
  analyzer and VS Code couldn't resolve their imports (about 1,700 false errors),
  because `tests/` had no package of its own.
