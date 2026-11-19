// A voice is harder than an instrument: vibrato, drift, a scoop into each
// note and a breath between them. It should still come out as the same tune.
import { test, expect, useTake, openApp, record, sheet, noteCount } from '../support/app.mjs';

const take = useTake('twinkle-sung');

test('Twinkle sung with vibrato comes out as its 14 notes', async ({ page }) => {
  await openApp(page);
  await record(page, take);

  await expect(sheet(page)).toBeVisible();
  expect(await noteCount(page)).toBe(14);
  await expect(sheet(page)).toHaveAccessibleName(/in treble clef$/);
});
