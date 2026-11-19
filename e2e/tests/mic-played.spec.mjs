// The whole recording path in a real browser: getUserMedia → AudioContext →
// pitch detection → notes on the staff. The Dart widget tests replace the
// microphone with pre-computed pitch frames, so only this covers the real path.
import { test, expect, useTake, openApp, record, sheet, noteCount } from '../support/app.mjs';

const take = useTake('twinkle-played');

test('Twinkle played on an instrument comes out as its 14 notes', async ({ page }) => {
  await openApp(page);
  await record(page, take);

  await expect(sheet(page)).toBeVisible();
  expect(await noteCount(page)).toBe(14);
  await expect(sheet(page)).toHaveAccessibleName(/in treble clef$/);
});
