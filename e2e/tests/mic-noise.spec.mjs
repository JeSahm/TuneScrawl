// A take with no pitch in it (a fan, a busy room) is refused, instead of
// being turned into made-up notes.
import { test, expect, useTake, openApp, record, sheet, ideaCard } from '../support/app.mjs';

const take = useTake('noise');

test('a take of pure noise writes no notes and says why', async ({ page }) => {
  await openApp(page);
  await record(page, take);

  // Shown on screen, and read out by screen readers through Flutter's live region.
  const notice = 'No notes written for this take';
  await expect(page.locator('flt-semantics').getByText(notice)).toBeVisible();
  await expect(page.locator('flt-announcement-polite')).toContainText(notice);

  await expect(sheet(page)).toHaveCount(0);
  await expect(ideaCard(page, 'Idea from')).toHaveCount(0);
});
