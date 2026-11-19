// Shared fixture and helpers for driving TuneScrawl in a real Chrome.
import { test as base, expect } from '@playwright/test';
import { origin } from '../playwright.config.mjs';
import { take } from './wav.mjs';

export { expect };

/**
 * Every test fails if the page asks for anything outside the local server,
 * because TuneScrawl promises to run fully offline. The browser also can't
 * resolve any host but localhost, so a stray request fails instead of
 * quietly working on a machine that happens to be online.
 */
export const test = base.extend({
  staysOffline: [async ({ context }, use) => {
    const outside = [];
    context.on('request', (r) => {
      const url = r.url();
      if (!(url.startsWith(`${origin}/`) || url.startsWith('data:') || url.startsWith('blob:'))) outside.push(url);
    });
    await use();
    expect(outside, 'requests that left the machine').toEqual([]);
  }, { auto: true }],
});

/**
 * Makes Chrome's microphone play the named take instead of a real mic, for
 * every test in the calling file. Chrome starts the file when the app opens
 * the microphone, and plays it once.
 */
export function useTake(name) {
  const t = take(name);
  test.use({
    launchOptions: {
      args: [
        '--use-fake-device-for-media-stream',
        '--use-fake-ui-for-media-stream',
        `--use-file-for-fake-audio-capture=${t.path}%noloop`,
        '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost, EXCLUDE 127.0.0.1',
        // Headless Chrome otherwise waits for a click before any audio plays.
        '--autoplay-policy=no-user-gesture-required',
      ],
    },
  });
  return t;
}

/** A button by its exact accessible name, e.g. "Start recording". */
export const button = (page, name) => page.getByRole('button', { name, exact: true });

/**
 * The sheet music, whose accessible name says how many notes it shows, e.g.
 * "Sheet music, 14 notes in treble clef". The staff can be tapped to explain
 * a symbol, so Flutter reports it as a button rather than an image.
 */
export const sheet = (page) => page.getByRole('button', { name: /^Sheet music, \d+ notes/ });

/** The accessible name of an element, however Flutter attached it. */
export const nameOf = (locator) => locator.evaluate((e) => e.getAttribute('aria-label') || e.textContent || '');

/** An entry in "Your ideas", e.g. "Idea from Nov 19, 3:50 PM 0:09 · 14 notes · 4 bars". */
export const ideaCard = (page, name) => page.getByRole('button', { name: new RegExp(`^${escape(name)}\\b`) });

const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * Loads (or reloads) the app and turns on Flutter's accessibility tree.
 * Flutter draws on a canvas, so without that tree there are no buttons or
 * text in the page for Playwright to find.
 */
export async function openApp(page) {
  await page.goto('/');
  await expect(async () => {
    await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
    await expect(button(page, 'Start recording')).toBeVisible({ timeout: 2_000 });
  }).toPass({ timeout: 90_000 });
}

/** Presses record, lets the take play through the fake mic, then presses stop. */
export async function record(page, t) {
  await button(page, 'Start recording').click();
  await expect(button(page, 'Stop recording')).toBeVisible();
  await page.waitForTimeout(t.seconds * 1000 + 800);
  await button(page, 'Stop recording').click();
  await expect(button(page, 'Start recording')).toBeVisible();
}

/** How many notes the sheet music says it shows. */
export async function noteCount(page) {
  return Number(/Sheet music, (\d+) notes/.exec(await nameOf(sheet(page)))?.[1]);
}

/** The name the app gave the newest idea, e.g. "Idea from Nov 19, 3:12 PM". */
export async function ideaName(page) {
  const cards = page.getByRole('button', { name: /^Idea from / });
  await expect(cards.first()).toBeVisible();
  const label = await nameOf(cards.first());
  const m = /Idea from [A-Z][a-z]{2} \d+, \d+:\d\d [AP]M/.exec(label);
  if (!m) throw new Error(`No idea name in "${label}"`);
  return m[0];
}
