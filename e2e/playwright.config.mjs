import { defineConfig } from '@playwright/test';

export const port = 8090;
export const origin = `http://127.0.0.1:${port}`;

export default defineConfig({
  testDir: './tests',
  // A take plays in real time (Twinkle is about 10 seconds), and the first
  // load compiles CanvasKit, so tests get longer than Playwright's default.
  timeout: 120_000,
  expect: { timeout: 15_000 },
  // Each worker is a whole Chrome running Flutter and real-time audio; more
  // than two at once starts to make takes stutter on a laptop.
  workers: 2,
  reporter: [['list'], ['html', { open: 'never' }]],
  use: {
    baseURL: `${origin}/`,
    channel: 'chrome', // the installed Chrome, so Playwright downloads no browser
    headless: true,
    viewport: { width: 1100, height: 760 },
    // Flutter's service worker would cache the app between reloads and hide
    // whether the ideas really come back from the browser's storage.
    serviceWorkers: 'block',
    permissions: ['microphone'],
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  webServer: {
    command: `"${process.execPath}" serve.mjs ${port}`,
    url: `${origin}/`,
    reuseExistingServer: true,
  },
});
