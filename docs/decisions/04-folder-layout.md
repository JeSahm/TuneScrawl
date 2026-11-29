# 04: Source and tests stay in `flutter_app/`

**Date:** 2026-11-29

## Context

CP-M4 asks for the app in `src/` and the test suite in `tests/`. A Flutter project
has to keep its code in `lib/` and its tests in `test/`, next to its `pubspec.yaml`.
`flutter test` and `flutter run` only work from that folder.

## Decision

The app stays in `flutter_app/lib/` and the tests in `flutter_app/test/`. The root
`README.md` names them as the source and the tests. `tests/` keeps copies of the
acceptance tests, grouped by story, so the evidence is easy to find. If a copy and
the live test differ, the one in `flutter_app/test/` is the one that runs.

## Rejected options

- **Rename `flutter_app/` to `src/`.** This would work, but it breaks the paths in
  `e2e/`, `flutter_app/tool/verify_offline.ps1` and the docs, the day the gate is
  due. It can be revisited before the final submission.
- **Move the tests to a root `tests/` folder.** Flutter wouldn't find them, so the
  suite wouldn't run.
