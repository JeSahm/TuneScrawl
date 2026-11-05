// Draws the staff, the live pitch trace, and the finished notation as SVG.
const Notation = (() => {
  const NS = 'http://www.w3.org/2000/svg';
  const GAP = 12;                 // space between staff lines
  const TOP = 58;                 // y of the top staff line
  const BOTTOM = TOP + 4 * GAP;   // y of the bottom staff line
  const HEIGHT = 186;
  const NAME_Y = BOTTOM + 58;     // plain-language note letters, below low ledger lines
  const LEFT = 80;                // where music starts, after the clef
  const LIVE_PX_PER_SEC = 90;
  const HEAD_OFFSET = 0.55;       // note head sits this far into its slot
  const MIN_PX_PER_UNIT = 32;
  const BAR_PAD = 14;

  // Diatonic position of the bottom staff line: E4 (treble), G2 (bass).
  const REF = { treble: 30, bass: 18 };
  const LETTER = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6];
  const SHARP = [0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0];
  const LETTERS = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
  const DIA_FLOAT = [0, 0.5, 1, 1.5, 2, 3, 3.5, 4, 4.5, 5, 5.5, 6, 7];

  const pc = (m) => ((m % 12) + 12) % 12;
  const dia = (m) => (Math.floor(m / 12) - 1) * 7 + LETTER[pc(m)];
  const noteName = (m) => LETTERS[LETTER[pc(m)]] + (SHARP[pc(m)] ? '♯' : '');

  function diaFloat(m) {
    const octave = Math.floor(m / 12);
    const f = m - octave * 12;
    const i = Math.floor(f);
    return (octave - 1) * 7 + DIA_FLOAT[i] + (DIA_FLOAT[i + 1] - DIA_FLOAT[i]) * (f - i);
  }

  const yOf = (d, clef) => BOTTOM - ((d - REF[clef]) * GAP) / 2;

  function el(name, attrs, parent) {
    const node = document.createElementNS(NS, name);
    for (const k in attrs) node.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(node);
    return node;
  }

  function createSheet(container) {
    const svg = el('svg', { class: 'staff', role: 'img', 'aria-label': 'Empty staff' });
    const staff = el('g', {}, svg);
    const trace = el('g', { class: 'trace-layer' }, svg);
    const notes = el('g', { class: 'note-layer' }, svg);
    container.appendChild(svg);

    let width = 0;
    let clef = 'treble';
    let live = null;
    let playing = null;

    function setWidth(w) {
      width = Math.max(Math.ceil(w), container.clientWidth || 600);
      svg.setAttribute('viewBox', `0 0 ${width} ${HEIGHT}`);
      svg.setAttribute('width', width);
      svg.setAttribute('height', HEIGHT);
      drawStaff();
    }

    function drawStaff() {
      staff.replaceChildren();
      for (let i = 0; i < 5; i++) {
        const y = TOP + i * GAP;
        el('line', { class: 'staff-line', x1: 12, x2: width - 12, y1: y, y2: y }, staff);
      }
      const glyph = el('text', { class: 'glyph clef', x: 20 }, staff);
      if (clef === 'treble') {
        glyph.textContent = '\u{1D11E}';
        glyph.setAttribute('y', TOP + 3 * GAP);
        glyph.setAttribute('font-size', 48);
      } else {
        glyph.textContent = '\u{1D122}';
        glyph.setAttribute('y', TOP + 3 * GAP + 7);
        glyph.setAttribute('font-size', 48);
      }
    }

    function traceY(m) {
      const y = yOf(diaFloat(m), clef);
      return Math.max(6, Math.min(HEIGHT - 34, y));
    }

    function drawTrace(points, xOf) {
      trace.replaceChildren();
      let run = [];
      const flush = () => {
        if (run.length > 1) el('polyline', { class: 'trace', points: run.join(' ') }, trace);
        run = [];
      };
      let prev = null;
      for (const p of points) {
        if (p.m == null) { flush(); prev = null; continue; }
        const m = prev != null && Math.abs(p.m - prev) < 1.5 ? prev * 0.5 + p.m * 0.5 : p.m;
        prev = m;
        run.push(`${xOf(p.t).toFixed(1)},${traceY(m).toFixed(1)}`);
      }
      flush();
    }

    function clear() {
      live = null;
      clef = 'treble';
      svg.classList.remove('is-settled', 'settling');
      trace.replaceChildren();
      notes.replaceChildren();
      svg.setAttribute('aria-label', 'Empty staff');
      container.scrollLeft = 0;
      setWidth(0);
    }

    // ---- Live recording -------------------------------------------------

    function startLive() {
      clear();
      live = { points: [], voiced: [], clefChosen: false, line: null, count: 0, prev: null };
      svg.setAttribute('aria-label', 'Live pitch trace of your recording');
    }

    const liveX = (t) => LEFT + t * LIVE_PX_PER_SEC;

    function liveAppend(t, m) {
      if (!live) return;
      live.points.push({ t, m });
      if (m == null) { live.line = null; live.prev = null; return; }

      if (!live.clefChosen) {
        live.voiced.push(m);
        if (live.voiced.length >= 15) {
          live.clefChosen = true;
          const sorted = [...live.voiced].sort((a, b) => a - b);
          const nextClef = sorted[Math.floor(sorted.length / 2)] < 57 ? 'bass' : 'treble';
          if (nextClef !== clef) {
            clef = nextClef;
            drawStaff();
            drawTrace(live.points, liveX);
            live.line = null;
            live.prev = null;
            return;
          }
        }
      }

      const x = liveX(t);
      if (x > width - 60) setWidth(width + 480);
      const sm = live.prev != null && Math.abs(m - live.prev) < 1.5 ? live.prev * 0.5 + m * 0.5 : m;
      const pt = `${x.toFixed(1)},${traceY(sm).toFixed(1)}`;
      if (!live.line || live.count > 120) {
        const start = live.line && live.lastPt ? live.lastPt + ' ' : '';
        live.line = el('polyline', { class: 'trace', points: start + pt }, trace);
        live.count = 0;
      } else {
        live.line.setAttribute('points', live.line.getAttribute('points') + ' ' + pt);
      }
      live.count++;
      live.lastPt = pt;
      live.prev = sm;

      const view = container.clientWidth;
      if (x > container.scrollLeft + view * 0.75) container.scrollLeft = x - view * 0.6;
    }

    // ---- Finished notation ----------------------------------------------

    function drawResult(res, frames, { settle = false } = {}) {
      live = null;
      clef = res.clef;
      const ppu = Math.max(MIN_PX_PER_UNIT, res.unit * LIVE_PX_PER_SEC);
      // Each barline gets its own breathing room so flags and sharps don't touch it.
      const slotX = (u) => LEFT + u * ppu + Math.floor(u / 8) * BAR_PAD;
      const barX = (b) => LEFT + b * 8 * ppu + (b - 1) * BAR_PAD + BAR_PAD / 2;
      setWidth(barX(res.totalUnits / 8) + 28);

      drawTrace(frames || [], (t) => slotX((t - res.t0) / res.unit) + HEAD_OFFSET * ppu);
      notes.replaceChildren();

      const heads = [];
      res.events.forEach((ev, i) => {
        const g = el('g', { class: 'ev', style: `--i:${Math.min(i, 40)}`, 'data-i': i }, notes);
        const cx = slotX(ev.at) + HEAD_OFFSET * ppu;
        if (ev.type === 'rest') drawRest(g, cx, ev.units);
        else heads[i] = drawNote(g, cx, ev, i > 0 && res.events[i - 1].tie);
      });

      // Ties between split notes.
      res.events.forEach((ev, i) => {
        if (!ev.tie || !heads[i] || !heads[i + 1]) return;
        const a = heads[i], b = heads[i + 1];
        const dir = a.stemUp ? 1 : -1;
        const y = a.y + dir * 8;
        const mid = (a.x + b.x) / 2;
        el('path', {
          class: 'tie',
          d: `M${a.x + 6} ${y} Q${mid} ${y + dir * 9} ${b.x - 6} ${y}`,
        }, notes);
      });

      // Barlines every 8 units; a final double bar at the end.
      const bars = res.totalUnits / 8;
      for (let b = 1; b < bars; b++) {
        const x = barX(b);
        el('line', { class: 'bar', x1: x, x2: x, y1: TOP, y2: BOTTOM }, notes);
      }
      const end = barX(bars);
      el('line', { class: 'bar', x1: end - 6, x2: end - 6, y1: TOP, y2: BOTTOM }, notes);
      el('rect', { class: 'bar-end', x: end - 3, y: TOP, width: 4, height: BOTTOM - TOP }, notes);

      svg.setAttribute('aria-label', `Sheet music, ${res.noteCount} notes in ${res.clef} clef`);
      svg.classList.add('is-settled');
      svg.classList.toggle('settling', settle);
      if (!settle) container.scrollLeft = 0;
    }

    function drawNote(g, cx, ev, continued) {
      g.classList.add('note');
      const d = dia(ev.midi);
      const ref = REF[clef];
      const y = yOf(d, clef);
      const step = d - ref;

      for (let k = -2; k >= step; k -= 2) {
        const ly = yOf(ref + k, clef);
        el('line', { class: 'ledger', x1: cx - 10, x2: cx + 10, y1: ly, y2: ly }, g);
      }
      for (let k = 10; k <= step; k += 2) {
        const ly = yOf(ref + k, clef);
        el('line', { class: 'ledger', x1: cx - 10, x2: cx + 10, y1: ly, y2: ly }, g);
      }

      if (SHARP[pc(ev.midi)] && !continued) {
        const x = cx - 17;
        el('path', {
          class: 'accidental',
          d: `M${x + 2} ${y - 9} V${y + 10} M${x + 6} ${y - 10} V${y + 9}`
            + ` M${x - 0.5} ${y - 2} L${x + 8.5} ${y - 5} M${x - 0.5} ${y + 4} L${x + 8.5} ${y + 1}`,
        }, g);
      }

      const open = ev.units >= 4;
      el('ellipse', {
        class: open ? 'head head-open' : 'head',
        cx, cy: y, rx: 6.4, ry: 4.5,
        transform: `rotate(-20 ${cx} ${y})`,
      }, g);

      const stemUp = step < 4;
      if (ev.units < 8) {
        const sx = stemUp ? cx + 5.7 : cx - 5.7;
        const tip = stemUp ? y - 3.5 * GAP : y + 3.5 * GAP;
        el('line', { class: 'stem', x1: sx, x2: sx, y1: y + (stemUp ? -1 : 1), y2: tip }, g);
        if (ev.units === 1) {
          const dy = stemUp ? 1 : -1;
          el('path', {
            class: 'flag',
            d: `M${sx} ${tip} c1 ${8 * dy} 11 ${11 * dy} 7 ${24 * dy}`,
          }, g);
        }
      }

      if (ev.units === 3 || ev.units === 6) {
        const onLine = step % 2 === 0;
        el('circle', { class: 'dot', cx: cx + 11, cy: onLine ? y - GAP / 2 : y, r: 1.9 }, g);
      }

      if (!continued) {
        const label = el('text', { class: 'note-name', x: cx, y: NAME_Y }, g);
        label.textContent = noteName(ev.midi);
      }
      return { x: cx, y, stemUp };
    }

    function drawRest(g, cx, units) {
      g.classList.add('rest');
      if (units === 8) {
        el('rect', { class: 'rest-block', x: cx - 6, y: TOP + GAP, width: 12, height: 6 }, g);
      } else if (units === 4) {
        el('rect', { class: 'rest-block', x: cx - 6, y: TOP + 2 * GAP - 6, width: 12, height: 6 }, g);
      } else {
        const r = el('text', { class: 'glyph rest-glyph', x: cx - 5, y: TOP + 2 * GAP + 9, 'font-size': 38 }, g);
        r.textContent = units === 2 ? '\u{1D13D}' : '\u{1D13E}';
      }
    }

    function highlight(i) {
      if (playing) playing.classList.remove('is-playing');
      playing = i == null ? null : notes.querySelector(`.ev[data-i="${i}"]`);
      if (!playing) return;
      playing.classList.add('is-playing');
      const box = playing.getBBox();
      const view = container.clientWidth;
      if (box.x > container.scrollLeft + view - 60 || box.x < container.scrollLeft) {
        container.scrollLeft = box.x - 80;
      }
    }

    return { clear, startLive, liveAppend, drawResult, highlight };
  }

  // Small piano-roll thumbnail so ideas in the library are easy to tell apart.
  function contour(res, w = 64, h = 28) {
    const notes = res ? res.events.filter((e) => e.type === 'note') : [];
    if (!notes.length) {
      return `<svg class="contour" viewBox="0 0 ${w} ${h}" width="${w}" height="${h}" aria-hidden="true"><line x1="4" x2="${w - 4}" y1="${h / 2}" y2="${h / 2}" /></svg>`;
    }
    const lo = Math.min(...notes.map((n) => n.midi));
    const hi = Math.max(...notes.map((n) => n.midi));
    const span = Math.max(hi - lo, 4);
    const total = res.totalUnits || 1;
    const bars = notes.map((n) => {
      const x = 2 + (n.at / total) * (w - 4);
      const bw = Math.max(2, (n.units / total) * (w - 4) - 1);
      const y = h - 4 - ((n.midi - lo) / span) * (h - 8);
      return `<rect x="${x.toFixed(1)}" y="${(y - 1.5).toFixed(1)}" width="${bw.toFixed(1)}" height="3" rx="1.5" />`;
    });
    return `<svg class="contour" viewBox="0 0 ${w} ${h}" width="${w}" height="${h}" aria-hidden="true">${bars.join('')}</svg>`;
  }

  return { createSheet, contour, noteName };
})();
