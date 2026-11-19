// The export buttons must hand over real files a notation or music app could
// open, holding the notes that were recorded. Each file is read back here.
import { readFile } from 'node:fs/promises';
import { test, expect, useTake, openApp, record, ideaName, button } from '../support/app.mjs';
import { twinkle, twinkleNames } from '../support/wav.mjs';

const take = useTake('twinkle-played');

/** Clicks an export button and returns the downloaded file's name and bytes. */
async function download(page, label) {
  const [file] = await Promise.all([page.waitForEvent('download'), button(page, label).click()]);
  return { name: file.suggestedFilename(), bytes: await readFile(await file.path()) };
}

/** The pitched notes in a MusicXML file, e.g. ["C4", "C4", "G4", ...]. */
function musicXmlNotes(xml) {
  return [...xml.matchAll(/<note>(.*?)<\/note>/g)]
    .map(([, n]) => /<step>([A-G])<\/step>(?:<alter>(-?\d)<\/alter>)?<octave>(\d)<\/octave>/.exec(n))
    .filter(Boolean)
    .map(([, step, alter, octave]) => `${step}${{ 1: '#', '-1': 'b' }[alter] ?? ''}${octave}`);
}

/** The pitches of every note-on in a single-track Standard MIDI File. */
function midiNotes(bytes) {
  let i = 14 + 8; // past MThd (14 bytes) and the MTrk header (8 bytes)
  const notes = [];
  let status = 0;
  const vlq = () => { let v = 0, b; do { b = bytes[i++]; v = (v << 7) | (b & 0x7f); } while (b & 0x80); return v; };
  while (i < bytes.length) {
    vlq(); // delta time
    if (bytes[i] & 0x80) status = bytes[i++];
    if (status === 0xff) { const type = bytes[i++]; const len = vlq(); i += len; if (type === 0x2f) break; continue; }
    const kind = status & 0xf0;
    if (kind === 0xc0 || kind === 0xd0) { i += 1; continue; }
    const [a, b] = [bytes[i++], bytes[i++]];
    if (kind === 0x90 && b > 0) notes.push(a);
  }
  return notes;
}

test('MusicXML, MIDI and PDF exports hold the recorded tune', async ({ page }) => {
  await openApp(page);
  await record(page, take);
  const name = await ideaName(page);
  const base = name.replace(/[^A-Za-z0-9 _-]+/g, '').trim();

  await test.step('MusicXML: the 14 notes of Twinkle, in order', async () => {
    const { name: file, bytes } = await download(page, 'MusicXML');
    expect(file).toBe(`${base}.musicxml`);
    const xml = bytes.toString('utf8');
    expect(xml).toContain('<score-partwise version="4.0">');
    expect(xml).toContain(`<work-title>${name}</work-title>`);
    expect(musicXmlNotes(xml)).toEqual(twinkleNames);
  });

  await test.step('MIDI: a valid file that plays the same pitches', async () => {
    const { name: file, bytes } = await download(page, 'MIDI');
    expect(file).toBe(`${base}.mid`);
    expect(bytes.subarray(0, 4).toString('latin1')).toBe('MThd');
    expect(bytes.subarray(14, 18).toString('latin1')).toBe('MTrk');
    expect(midiNotes(bytes)).toEqual(twinkle.map(([midi]) => midi));
  });

  await test.step('PDF: a complete PDF document', async () => {
    const { name: file, bytes } = await download(page, 'PDF');
    expect(file).toBe(`${base}.pdf`);
    const text = bytes.toString('latin1');
    expect(text.startsWith('%PDF-')).toBe(true);
    expect(text.trimEnd().endsWith('%%EOF')).toBe(true);
    expect(text).toMatch(/\/Type\s*\/Page\b/);
  });
});
