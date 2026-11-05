// Turns a stream of pitch frames into notes, then into bars of 4/4 notation.
// Durations are counted in eighth notes ("units"); a bar is 8 units.
const Transcribe = (() => {
  const MIN_NOTE_SEC = 0.07;
  const GAP_FRAMES = 3;          // unvoiced frames that end a note
  const CHANGE_FRAMES = 3;       // frames at a new pitch that start a new note
  const CHANGE_SEMITONES = 0.75;
  const DIP_RATIO = 0.45;
  const SWELL_RATIO = 0.7;
  const BAR = 8;
  const NOTE_PIECES = [8, 6, 4, 3, 2, 1];
  const REST_PIECES = [8, 4, 2, 1];

  function median(values) {
    const s = [...values].sort((x, y) => x - y);
    const n = s.length;
    return n % 2 ? s[(n - 1) / 2] : (s[n / 2 - 1] + s[n / 2]) / 2;
  }

  // frames: [{ t: seconds, m: midi float | null }]
  function segment(frames) {
    const smooth = frames.map((f, i) => {
      if (f.m == null) return null;
      const w = [];
      for (let k = i - 2; k <= i + 2; k++) {
        const g = frames[k];
        if (g && g.m != null) w.push(g.m);
      }
      return median(w);
    });

    const notes = [];
    let cur = null;
    let pending = [];
    let gap = 0;

    const close = (endT) => {
      if (cur && endT - cur.start >= MIN_NOTE_SEC) {
        notes.push({ start: cur.start, end: endT, midi: Math.round(median(cur.ms)), reattack: cur.reattack });
      }
      cur = null;
      pending = [];
    };

    for (let i = 0; i < frames.length; i++) {
      const t = frames[i].t;
      const m = smooth[i];
      const a = frames[i].a;

      // A dip in loudness followed by a swell is a new note, even at the same pitch.
      if (cur && a != null) {
        if (a < DIP_RATIO * cur.peak) cur.dip = true;
        else if (cur.dip && m != null && a > SWELL_RATIO * cur.peak) {
          close(t);
          cur = { start: t, ms: [m], peak: a, reattack: true };
          gap = 0;
          continue;
        }
        cur.peak = Math.max(cur.peak * 0.97, a);
      }

      if (m == null) {
        gap++;
        if (cur && gap === GAP_FRAMES) close(frames[i - GAP_FRAMES + 1].t);
        continue;
      }
      gap = 0;
      if (!cur) {
        cur = { start: t, ms: [m], peak: a || 0 };
        continue;
      }
      const ref = median(cur.ms.slice(-8));
      if (Math.abs(m - ref) > CHANGE_SEMITONES) {
        pending.push({ t, m });
        if (pending.length >= CHANGE_FRAMES) {
          const start = pending[0].t;
          const ms = pending.map((p) => p.m);
          close(start);
          cur = { start, ms, peak: a || 0 };
        }
      } else {
        for (const p of pending) cur.ms.push(p.m);
        pending = [];
        cur.ms.push(m);
      }
    }
    if (cur && frames.length) close(frames[frames.length - 1].t + 0.03);

    // Rejoin a note that was split by a tiny break at the same pitch.
    const out = [];
    for (const n of notes) {
      const prev = out[out.length - 1];
      if (prev && !n.reattack && prev.midi === n.midi && n.start - prev.end < 0.06) prev.end = n.end;
      else out.push({ ...n });
    }
    return out;
  }

  function estimateBpm(notes) {
    let beat;
    if (notes.length > 1) {
      const iois = [];
      for (let i = 0; i < notes.length - 1; i++) iois.push(notes[i + 1].start - notes[i].start);
      beat = median(iois);
    } else {
      beat = notes[0].end - notes[0].start;
    }
    let bpm = 60 / Math.max(beat, 0.05);
    while (bpm > 160) bpm /= 2;
    while (bpm < 60) bpm *= 2;
    return Math.round(bpm);
  }

  function quantize(notes) {
    const bpm = estimateBpm(notes);
    const unit = 30 / bpm; // seconds per eighth note
    const t0 = notes[0].start;

    const onsets = notes.map((n) => Math.round((n.start - t0) / unit));
    for (let i = 1; i < onsets.length; i++) {
      if (onsets[i] <= onsets[i - 1]) onsets[i] = onsets[i - 1] + 1;
    }

    const raw = [];
    notes.forEach((n, i) => {
      let len = Math.max(1, Math.round((n.end - n.start) / unit));
      if (i + 1 < notes.length) {
        const room = onsets[i + 1] - onsets[i];
        // A short breath between notes reads as legato, not as a rest.
        if (room - len <= 1) len = room;
        len = Math.min(len, room);
        raw.push({ type: 'note', midi: n.midi, units: len, source: i });
        if (room > len) raw.push({ type: 'rest', units: room - len });
      } else {
        raw.push({ type: 'note', midi: n.midi, units: len, source: i });
      }
    });

    const used = raw.reduce((s, r) => s + r.units, 0);
    if (used % BAR) raw.push({ type: 'rest', units: BAR - (used % BAR) });

    // Split at barlines and into writable durations, tying split notes.
    const events = [];
    let pos = 0;
    for (const r of raw) {
      let left = r.units;
      while (left > 0) {
        const room = BAR - (pos % BAR);
        const take = Math.min(left, room);
        const pieces = r.type === 'rest' ? REST_PIECES : NOTE_PIECES;
        const piece = pieces.find((p) => p <= take);
        left -= piece;
        events.push({
          type: r.type,
          midi: r.midi,
          units: piece,
          at: pos,
          tie: r.type === 'note' && left > 0,
        });
        pos += piece;
      }
    }

    const midis = notes.map((n) => n.midi);
    return {
      bpm,
      unit,
      t0,
      clef: median(midis) < 57 ? 'bass' : 'treble',
      events,
      totalUnits: pos,
      noteCount: notes.length,
    };
  }

  function run(frames) {
    const notes = segment(frames || []);
    if (!notes.length) return null;
    return quantize(notes);
  }

  return { run, segment };
})();
