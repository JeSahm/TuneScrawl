// Test audio made in code, ported from flutter_app/test/support/synth.dart, so
// the browser's fake microphone hears the same kinds of sound the Dart tests
// use. Each WAV is written once to the temp folder and reused.
import { mkdirSync, existsSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

export const sampleRate = 48000;

/** "Twinkle, Twinkle" bars 1 to 4: C C G G A A G, F F E E D D C. */
export const twinkle = [
  [60, 1], [60, 1], [67, 1], [67, 1], [69, 1], [69, 1], [67, 2],
  [65, 1], [65, 1], [64, 1], [64, 1], [62, 1], [62, 1], [60, 2],
];

/** The pitches of [twinkle] as MusicXML spells them, e.g. "C4". */
export const twinkleNames = ['C4', 'C4', 'G4', 'G4', 'A4', 'A4', 'G4', 'F4', 'F4', 'E4', 'E4', 'D4', 'D4', 'C4'];

const hz = (midi) => 440 * 2 ** ((midi - 69) / 12);

/** Small seeded random numbers, so every run writes the same file. */
function random(seed) {
  let s = seed >>> 0 || 1;
  return () => ((s = (s * 1664525 + 1013904223) >>> 0) / 2 ** 32);
}

function seconds(beats, bpm) {
  return beats * (60 / bpm);
}

/** A plucked or struck instrument: exact pitch, bright harmonics, decaying tail. */
export function instrument(melody, { bpm = 100 } = {}) {
  const parts = melody.map(([midi, beats]) => {
    const len = Math.round(seconds(beats, bpm) * sampleRate);
    const f = hz(midi);
    const out = new Float32Array(len);
    for (let i = 0; i < len; i++) {
      const t = i / sampleRate;
      const env = Math.min(1, t / 0.005) * Math.min(1, (len - i) / (0.03 * sampleRate)) * Math.exp(-1.8 * t);
      let s = 0;
      for (let k = 1; k <= 6; k++) s += Math.sin(2 * Math.PI * f * k * t) / k ** 1.3;
      out[i] = 0.25 * env * s;
    }
    return out;
  });
  return withQuiet(parts);
}

/** A human voice: vibrato, drift, a scoop into each note, breath between notes. */
export function voice(melody, { bpm = 100, seed = 7 } = {}) {
  const rnd = random(seed);
  let drift = 0;
  const formants = [1.0, 0.7, 0.45, 0.3, 0.18, 0.1];
  const parts = melody.map(([midi, beats]) => {
    const len = Math.round(seconds(beats, bpm) * sampleRate);
    const sung = len - Math.round(0.06 * sampleRate);
    const f0 = hz(midi);
    let phase = 0;
    drift = Math.max(-15, Math.min(15, drift + (rnd() - 0.5) * 12));
    const out = new Float32Array(len);
    for (let i = 0; i < len; i++) {
      const noise = (rnd() * 2 - 1) * 0.012;
      if (i >= sung) { out[i] = noise; continue; }
      const t = i / sampleRate;
      const scoop = t < 0.06 ? -80 * (1 - t / 0.06) : 0;
      const cents = 30 * Math.sin(2 * Math.PI * 5.5 * t) + drift + scoop;
      phase += (2 * Math.PI * f0 * 2 ** (cents / 1200)) / sampleRate;
      const env = Math.min(1, t / 0.04) * Math.min(1, (sung - i) / (0.04 * sampleRate));
      let s = 0;
      for (let k = 0; k < formants.length; k++) s += formants[k] * Math.sin((k + 1) * phase);
      out[i] = 0.18 * env * s + noise;
    }
    return out;
  });
  return withQuiet(parts);
}

/** Broadband noise, like a fan or a busy room, with no pitch at all. */
export function noise({ seconds: secs = 3, level = 0.2, seed = 3 } = {}) {
  const rnd = random(seed);
  const out = new Float32Array(Math.round(secs * sampleRate));
  for (let i = 0; i < out.length; i++) out[i] = (rnd() * 2 - 1) * level;
  return out;
}

/** Half a second of quiet before the take and a moment after, like a real press of record. */
function withQuiet(parts) {
  const lead = Math.round(0.5 * sampleRate);
  const tail = Math.round(0.3 * sampleRate);
  const total = parts.reduce((n, p) => n + p.length, lead + tail);
  const out = new Float32Array(total);
  let at = lead;
  for (const p of parts) { out.set(p, at); at += p.length; }
  return out;
}

/** 16-bit mono PCM, the format Chrome's fake microphone reads. */
function encode(samples) {
  const data = Buffer.alloc(samples.length * 2);
  samples.forEach((v, i) => data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), i * 2));
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8);
  h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22);
  h.writeUInt32LE(sampleRate, 24); h.writeUInt32LE(sampleRate * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34);
  h.write('data', 36); h.writeUInt32LE(data.length, 40);
  return Buffer.concat([h, data]);
}

const takes = {
  'twinkle-played': () => instrument(twinkle),
  'twinkle-sung': () => voice(twinkle),
  'noise': () => noise(),
};

/**
 * Writes the named take to a WAV file (once) and returns its path and length.
 * @param {keyof typeof takes} name
 */
export function take(name) {
  const dir = join(tmpdir(), 'tunescrawl-e2e');
  const path = join(dir, `${name}.wav`);
  const samples = takes[name]();
  if (!existsSync(path)) {
    mkdirSync(dir, { recursive: true });
    writeFileSync(path, encode(samples));
  }
  return { path, seconds: samples.length / sampleRate };
}
