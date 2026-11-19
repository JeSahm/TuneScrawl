// Ideas live in the browser's own storage (IndexedDB), so they must survive a
// full page reload, play back on Web Audio, and stay gone once deleted.
import { test, expect, useTake, openApp, record, sheet, noteCount, ideaName, ideaCard, button } from '../support/app.mjs';

const take = useTake('twinkle-played');

test('an idea is saved, survives a reload, plays, and stays deleted', async ({ page }) => {
  await openApp(page);
  await record(page, take);
  const name = await ideaName(page);

  await test.step('still listed after a reload, and opens with the same notes', async () => {
    await openApp(page);
    await expect(ideaCard(page, name)).toBeVisible();
    await ideaCard(page, name).click();
    await expect(sheet(page)).toBeVisible();
    expect(await noteCount(page)).toBe(14);
  });

  await test.step('plays the notes, and playback ends by itself', async () => {
    await button(page, 'Play').click();
    await expect(button(page, 'Stop')).toBeVisible({ timeout: 5_000 });
    await expect(button(page, 'Play')).toBeVisible({ timeout: 30_000 });
  });

  await test.step('deleted, and still gone after another reload', async () => {
    await button(page, 'Delete idea').click();
    await expect(page.getByText('This can’t be undone.')).toBeVisible();
    await button(page, 'Delete').click();
    await expect(ideaCard(page, name)).toHaveCount(0);

    await openApp(page);
    await expect(ideaCard(page, name)).toHaveCount(0);
    await expect(sheet(page)).toHaveCount(0);
  });
});
