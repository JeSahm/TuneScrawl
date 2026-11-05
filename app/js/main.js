(() => {
  const PENDING_KEY = 'tunescrawl.pending';
  const SAMPLE_MS = 30;
  const AUTOSAVE_MS = 2000;

  const $ = (id) => document.getElementById(id);
  const ui = {
    app: $('app'),
    notices: $('notices'),
    prompt: $('prompt'),
    fields: $('idea-fields'),
    title: $('title'),
    meta: $('meta'),
    saveStatus: $('save-status'),
    sheet: $('sheet'),
    record: $('record'),
    pause: $('pause'),
    deckPrimary: $('deck-primary'),
    deckSecondary: $('deck-secondary'),
    playback: $('playback'),
    playNotes: $('play-notes'),
    playAudio: $('play-audio'),
    del: $('delete'),
    list: $('idea-list'),
    libraryEmpty: $('library-empty'),
  };

  const sheet = Notation.createSheet(ui.sheet);
  let current = null;   // idea on screen
  let rec = null;       // live recording session
  let player = null;    // { stop() }
  let storageOk = true;

  // ---- Formatting -------------------------------------------------------

  const clock = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
  const when = (ts) => new Date(ts).toLocaleString(undefined, {
    month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit',
  });
  const timeOnly = (ts) => new Date(ts).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
  const uid = () => (crypto.randomUUID ? crypto.randomUUID()
    : Date.now().toString(36) + Math.random().toString(36).slice(2));
  const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;

  // ---- Pending marker: survives even if IndexedDB never got a write ------

  function readPending() {
    try { return JSON.parse(localStorage.getItem(PENDING_KEY)); } catch { return null; }
  }
  function writePending(idea) {
    try { localStorage.setItem(PENDING_KEY, JSON.stringify({ id: idea.id, startedAt: idea.createdAt })); } catch {}
  }
  function clearPending() {
    try { localStorage.removeItem(PENDING_KEY); } catch {}
  }

  // ---- Notices ----------------------------------------------------------

  function notify(text, { error = false, actions = [], key } = {}) {
    if (key) dismiss(key);
    const box = document.createElement('div');
    box.className = 'notice' + (error ? ' is-error' : '');
    box.setAttribute('role', error ? 'alert' : 'status');
    if (key) box.dataset.key = key;
    const p = document.createElement('p');
    p.className = 'notice-text';
    p.textContent = text;
    box.appendChild(p);
    const row = document.createElement('div');
    row.className = 'notice-actions';
    const all = actions.length ? actions : [{ label: 'Dismiss' }];
    all.forEach((a, i) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'btn' + (i === 0 && actions.length ? ' btn-solid' : '');
      b.textContent = a.label;
      b.addEventListener('click', async () => {
        if (a.run) await a.run();
        box.remove();
      });
      row.appendChild(b);
    });
    box.appendChild(row);
    ui.notices.appendChild(box);
    return box;
  }
  function dismiss(key) {
    ui.notices.querySelectorAll(`[data-key="${key}"]`).forEach((n) => n.remove());
  }

  // ---- Screen states ----------------------------------------------------

  function setMode(mode) {
    ui.app.dataset.mode = mode;
    const recording = mode === 'recording';
    ui.record.setAttribute('aria-label', recording ? 'Stop and write it down' : 'Record an idea');
    ui.prompt.hidden = mode !== 'idle';
    ui.fields.hidden = mode === 'idle';
    ui.playback.hidden = mode !== 'viewing';
    ui.pause.hidden = !recording;
    if (!recording) setPaused(false);
    if (recording) {
      ui.deckPrimary.textContent = 'Recording 0:00';
      ui.deckSecondary.textContent = 'Press stop when you’re done. Your idea is saved as you go.';
    } else {
      ui.deckPrimary.textContent = mode === 'viewing' ? 'Record another idea' : 'Record an idea';
      ui.deckSecondary.textContent = 'Hum, sing, or play one note at a time. There’s nothing to set up.';
      ui.record.style.setProperty('--level', 0);
    }
  }

  function setPaused(paused) {
    ui.app.dataset.paused = paused ? 'true' : 'false';
    ui.pause.setAttribute('aria-label', paused ? 'Resume recording' : 'Pause recording');
    if (!rec) return;
    if (paused) {
      ui.deckPrimary.textContent = `Paused at ${clock(rec.idea.duration)}`;
      ui.deckSecondary.textContent = 'Resume when you’re ready. Everything so far is saved.';
      ui.record.style.setProperty('--level', 0);
    } else {
      ui.deckPrimary.textContent = `Recording ${clock(rec.idea.duration)}`;
      ui.deckSecondary.textContent = 'Press stop when you’re done. Your idea is saved as you go.';
    }
  }

  // Pausing suspends the audio clock, so the take's timeline (and the trace) picks up
  // exactly where it stopped. A short silence is logged so a held note ends at the pause.
  async function togglePause() {
    const r = rec;
    if (!r) return;
    if (!r.paused) {
      r.paused = true;
      clearInterval(r.sampler);
      const t = Math.round(r.idea.duration * 1000) / 1000;
      for (let i = 0; i < 3; i++) r.idea.frames.push({ t, m: null, a: 0 });
      sheet.liveAppend(t, null);
      if (r.recorder && r.recorder.state === 'recording') r.recorder.pause();
      await r.ctx.suspend();
      setPaused(true);
      autosave();
    } else {
      await r.ctx.resume();
      if (r.recorder && r.recorder.state === 'paused') r.recorder.resume();
      r.paused = false;
      r.sampler = setInterval(sample, SAMPLE_MS);
      setPaused(false);
    }
  }

  function showIdea(idea) {
    current = idea;
    ui.title.value = idea.title;
    const r = idea.result;
    const parts = [`Recorded ${when(idea.createdAt)}`, `${clock(idea.duration)} long`];
    if (r) parts.push(plural(r.noteCount, 'note'), `about ${r.bpm} beats a minute`);
    ui.meta.textContent = parts.join(', ') + '.';
    ui.playNotes.disabled = !r;
    setMode('viewing');
    highlightLibrary();
  }

  function showEmpty() {
    current = null;
    sheet.clear();
    setMode('idle');
    ui.saveStatus.textContent = '';
    highlightLibrary();
  }

  // ---- Library ----------------------------------------------------------

  async function refreshLibrary() {
    let ideas = [];
    try { ideas = await Store.listIdeas(); } catch { ideas = []; }
    ideas.sort((a, b) => b.createdAt - a.createdAt);
    ui.list.replaceChildren();
    ui.libraryEmpty.hidden = ideas.length > 0;
    for (const idea of ideas) {
      if (rec && rec.idea.id === idea.id) continue;
      const li = document.createElement('li');
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'idea-item';
      b.dataset.id = idea.id;
      b.innerHTML = Notation.contour(idea.result);
      const name = document.createElement('span');
      name.className = 'idea-name';
      name.textContent = idea.title;
      const sub = document.createElement('span');
      sub.className = 'idea-sub';
      sub.textContent = `${when(idea.createdAt)}, ${clock(idea.duration)}`;
      if (idea.status === 'draft') {
        const flag = document.createElement('span');
        flag.className = 'idea-flag';
        flag.textContent = 'Interrupted';
        sub.appendChild(flag);
      }
      b.append(name, sub);
      b.addEventListener('click', () => openIdea(idea.id));
      li.appendChild(b);
      ui.list.appendChild(li);
    }
    highlightLibrary();
    return ideas;
  }

  function highlightLibrary() {
    ui.list.querySelectorAll('.idea-item').forEach((b) => {
      b.setAttribute('aria-current', current && b.dataset.id === current.id ? 'true' : 'false');
    });
  }

  async function openIdea(id) {
    if (rec) return;
    stopPlayback();
    dismiss('draft');
    let idea;
    try { idea = await Store.getIdea(id); } catch (e) { idea = null; }
    if (!idea) {
      notify('That idea couldn’t be opened. It may have been deleted in another tab.', { error: true });
      await refreshLibrary();
      return;
    }
    if (idea.status === 'draft' && !idea.result) idea.result = Transcribe.run(idea.frames);
    if (idea.result) sheet.drawResult(idea.result, idea.frames);
    else sheet.clear();
    ui.saveStatus.textContent = idea.status === 'draft' ? '' : 'Saved';
    showIdea(idea);
    if (idea.status === 'draft') offerDraft(idea);
  }

  function offerDraft(idea) {
    const text = idea.result
      ? `This recording was interrupted at ${clock(idea.duration)}. Everything up to that point is written below.`
      : `This recording was interrupted at ${clock(idea.duration)} before any notes were heard.`;
    const actions = [];
    if (idea.result) actions.push({ label: 'Keep this idea', run: () => keepDraft(idea) });
    actions.push({ label: 'Discard', run: () => removeIdea(idea, { confirmFirst: false }) });
    notify(text, { key: 'draft', actions });
  }

  async function keepDraft(idea) {
    idea.status = 'saved';
    idea.updatedAt = Date.now();
    try {
      await Store.putIdea(idea);
      ui.saveStatus.textContent = 'Saved';
    } catch (e) {
      notify(`This idea wasn’t saved: ${e.message}. Try again, or download the recording to keep it.`, {
        error: true,
        actions: [{ label: 'Download recording', run: () => downloadAudio(idea) }, { label: 'Dismiss' }],
      });
    }
    await refreshLibrary();
  }

  async function removeIdea(idea, { confirmFirst = true } = {}) {
    if (confirmFirst && !confirm(`Delete “${idea.title}”? This can’t be undone.`)) return;
    stopPlayback();
    try { await Store.deleteIdea(idea.id); } catch (e) {
      notify(`“${idea.title}” wasn’t deleted: ${e.message}.`, { error: true });
      return;
    }
    if (current && current.id === idea.id) showEmpty();
    await refreshLibrary();
  }

  // ---- Recording --------------------------------------------------------

  async function startRecording() {
    stopPlayback();
    dismiss('draft');
    dismiss('take');

    let stream;
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false },
      });
    } catch (e) {
      const text = e && e.name === 'NotAllowedError'
        ? 'TuneScrawl needs your microphone to hear your idea. Allow microphone access from the icon in your browser’s address bar, then press record again.'
        : e && e.name === 'NotFoundError'
          ? 'No microphone was found. Connect one, then press record again.'
          : `The microphone couldn’t start (${e && e.message ? e.message : 'unknown error'}). Close other apps using it, then press record again.`;
      notify(text, { error: true, key: 'mic' });
      return;
    }
    dismiss('mic');

    const ctx = new AudioContext();
    const analyser = ctx.createAnalyser();
    analyser.fftSize = 2048;
    ctx.createMediaStreamSource(stream).connect(analyser);

    const now = Date.now();
    const idea = {
      id: uid(),
      title: `Idea from ${when(now)}`,
      createdAt: now,
      updatedAt: now,
      duration: 0,
      frames: [],
      status: 'draft',
      result: null,
    };
    writePending(idea);

    let recorder = null;
    const chunks = [];
    try {
      recorder = new MediaRecorder(stream);
      recorder.ondataavailable = (e) => { if (e.data && e.data.size) chunks.push(e.data); };
      recorder.start(1000);
    } catch { recorder = null; }

    rec = {
      idea, stream, ctx, analyser, recorder, chunks,
      buf: new Float32Array(analyser.fftSize),
      t0: ctx.currentTime,
      saveFailed: false,
      saving: false,
    };

    current = idea;
    ui.title.value = idea.title;
    ui.meta.textContent = '';
    ui.saveStatus.textContent = '';
    sheet.startLive();
    setMode('recording');
    highlightLibrary();

    rec.sampler = setInterval(sample, SAMPLE_MS);
    rec.saver = setInterval(autosave, AUTOSAVE_MS);
    autosave();
  }

  function sample() {
    if (!rec) return;
    const { analyser, buf, ctx, t0, idea } = rec;
    analyser.getFloatTimeDomainData(buf);
    const r = Pitch.detect(buf, ctx.sampleRate);
    const t = Math.max(0, ctx.currentTime - t0);
    const m = r.freq > 0 ? Pitch.toMidi(r.freq) : null;
    idea.frames.push({
      t: Math.round(t * 1000) / 1000,
      m: m == null ? null : Math.round(m * 100) / 100,
      a: Math.round(r.rms * 1000) / 1000,
    });
    idea.duration = t;
    sheet.liveAppend(t, m);
    ui.record.style.setProperty('--level', Math.min(1, r.rms * 7).toFixed(2));
    ui.deckPrimary.textContent = `Recording ${clock(t)}`;
  }

  const audioBlob = (r) => (r.chunks.length
    ? new Blob(r.chunks, { type: (r.recorder && r.recorder.mimeType) || 'audio/webm' })
    : null);

  async function autosave() {
    const r = rec;
    if (!r || r.saving || !storageOk) return;
    r.saving = true;
    r.idea.updatedAt = Date.now();
    try {
      await Store.putIdea(r.idea);
      const blob = audioBlob(r);
      if (blob) await Store.putAudio(r.idea.id, blob);
      if (rec === r) ui.saveStatus.textContent = `Draft saved at ${clock(r.idea.duration)}`;
    } catch (e) {
      if (!r.saveFailed) {
        r.saveFailed = true;
        notify(`Autosave stopped working (${e.message}). Keep going. When you stop, download the recording so this idea isn’t lost.`, { error: true, key: 'autosave' });
      }
      if (rec === r) ui.saveStatus.textContent = 'Not saved';
    } finally {
      r.saving = false;
    }
  }

  async function stopRecording() {
    const r = rec;
    if (!r) return;
    clearInterval(r.sampler);
    clearInterval(r.saver);
    await new Promise((resolve) => {
      if (r.recorder && r.recorder.state !== 'inactive') {
        r.recorder.onstop = resolve;
        r.recorder.stop();
      } else resolve();
    });
    r.stream.getTracks().forEach((t) => t.stop());
    r.ctx.close();
    rec = null;

    const idea = r.idea;
    const blob = audioBlob(r);
    idea.result = Transcribe.run(idea.frames);

    if (!idea.result) {
      try { await Store.deleteIdea(idea.id); } catch {}
      clearPending();
      showEmpty();
      await refreshLibrary();
      notify('No notes were heard in that take. Hum a little louder or move closer to the microphone, then record again.', { key: 'take' });
      return;
    }

    idea.status = 'saved';
    idea.updatedAt = Date.now();
    sheet.drawResult(idea.result, idea.frames, { settle: true });
    showIdea(idea);

    try {
      await Store.putIdea(idea);
      if (blob) await Store.putAudio(idea.id, blob);
      clearPending();
      dismiss('autosave');
      ui.saveStatus.textContent = 'Saved';
    } catch (e) {
      ui.saveStatus.textContent = 'Not saved';
      r.saveFailed = true;
    }
    if (r.saveFailed) {
      idea._blob = blob;
      notify('This idea isn’t saved in TuneScrawl. Download the recording now so you don’t lose it.', {
        error: true,
        key: 'autosave',
        actions: [{ label: 'Download recording', run: () => downloadAudio(idea) }, { label: 'Dismiss' }],
      });
    }
    await refreshLibrary();
  }

  // ---- Playback ---------------------------------------------------------

  function stopPlayback() {
    if (player) player.stop();
    player = null;
  }

  function setPressed(btn, on, idleLabel) {
    btn.setAttribute('aria-pressed', on ? 'true' : 'false');
    btn.textContent = on ? 'Stop' : idleLabel;
  }

  function playNotes() {
    if (player && player.kind === 'notes') return stopPlayback();
    stopPlayback();
    const res = current && current.result;
    if (!res) return;

    const ctx = new AudioContext();
    const out = ctx.createGain();
    out.gain.value = 0.22;
    out.connect(ctx.destination);
    const start = ctx.currentTime + 0.12;
    const timers = [];

    res.events.forEach((ev, i) => {
      const at = ev.at * res.unit;
      timers.push(setTimeout(() => sheet.highlight(i), (at + 0.12) * 1000));
      if (ev.type !== 'note' || (i > 0 && res.events[i - 1].tie)) return;
      let units = ev.units;
      for (let j = i; res.events[j].tie; j++) units += res.events[j + 1].units;
      const t = start + at;
      const len = units * res.unit * 0.92;
      const osc = ctx.createOscillator();
      const g = ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.value = 440 * 2 ** ((ev.midi - 69) / 12);
      g.gain.setValueAtTime(0, t);
      g.gain.linearRampToValueAtTime(1, t + 0.015);
      g.gain.exponentialRampToValueAtTime(0.5, t + 0.2);
      g.gain.setValueAtTime(0.5, t + Math.max(0.2, len - 0.06));
      g.gain.exponentialRampToValueAtTime(0.001, t + len);
      osc.connect(g).connect(out);
      osc.start(t);
      osc.stop(t + len + 0.02);
    });
    timers.push(setTimeout(stopPlayback, (res.totalUnits * res.unit + 0.3) * 1000));

    setPressed(ui.playNotes, true, 'Play notes');
    player = {
      kind: 'notes',
      stop() {
        timers.forEach(clearTimeout);
        ctx.close();
        sheet.highlight(null);
        setPressed(ui.playNotes, false, 'Play notes');
      },
    };
  }

  async function playAudio() {
    if (player && player.kind === 'audio') return stopPlayback();
    stopPlayback();
    if (!current) return;
    let blob = current._blob || null;
    try { blob = blob || await Store.getAudio(current.id); } catch {}
    if (!blob) {
      notify('There’s no recording saved for this idea, only its notes.', { key: 'audio' });
      return;
    }
    const url = URL.createObjectURL(blob);
    const audio = new Audio(url);
    const done = () => stopPlayback();
    audio.addEventListener('ended', done);
    audio.play().catch(() => {
      notify('The recording couldn’t be played in this browser.', { error: true, key: 'audio' });
      done();
    });
    setPressed(ui.playAudio, true, 'Play recording');
    player = {
      kind: 'audio',
      stop() {
        audio.pause();
        URL.revokeObjectURL(url);
        setPressed(ui.playAudio, false, 'Play recording');
      },
    };
  }

  async function downloadAudio(idea) {
    let blob = idea._blob || null;
    try { blob = blob || await Store.getAudio(idea.id); } catch {}
    if (!blob) {
      notify('There’s no recording to download for this idea.', { error: true });
      return;
    }
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `${idea.title.replace(/[\\/:*?"<>|]+/g, '-')}.webm`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  }

  // ---- Events -----------------------------------------------------------

  ui.record.addEventListener('click', () => (rec ? stopRecording() : startRecording()));
  ui.pause.addEventListener('click', togglePause);
  ui.playNotes.addEventListener('click', playNotes);
  ui.playAudio.addEventListener('click', playAudio);
  ui.del.addEventListener('click', () => current && removeIdea(current));

  async function saveTitle() {
    if (!current) return;
    const next = ui.title.value.trim() || `Idea from ${when(current.createdAt)}`;
    if (next === current.title) { ui.title.value = next; return; }
    current.title = next;
    ui.title.value = next;
    if (rec) return; // saved with the next autosave
    try {
      await Store.putIdea(current);
      ui.saveStatus.textContent = 'Saved';
    } catch (e) {
      ui.saveStatus.textContent = 'Not saved';
      notify(`The new name wasn’t saved: ${e.message}.`, { error: true });
    }
    await refreshLibrary();
  }
  ui.title.addEventListener('change', saveTitle);
  ui.title.addEventListener('keydown', (e) => { if (e.key === 'Enter') ui.title.blur(); });

  // Best-effort save if the page goes away mid-take, plus a leave warning.
  window.addEventListener('pagehide', () => { if (rec) autosave(); });
  document.addEventListener('visibilitychange', () => { if (rec && document.hidden) autosave(); });
  window.addEventListener('beforeunload', (e) => {
    if (rec) { autosave(); e.preventDefault(); e.returnValue = ''; }
  });

  // ---- Theme ------------------------------------------------------------
  // Follows the system setting until the person picks one; the pick is remembered.

  const THEME_KEY = 'tunescrawl.theme';
  const MOON = 'M13 9.5A5.5 5.5 0 0 1 6.5 3a5.5 5.5 0 1 0 6.5 6.5Z';
  const SUN = 'M8 5a3 3 0 1 0 0 6a3 3 0 1 0 0-6ZM8 1v1.5M8 13.5V15M1 8h1.5M13.5 8H15M3 3l1 1M12 12l1 1M3 13l1-1M12 4l1-1';
  const systemDark = window.matchMedia('(prefers-color-scheme: dark)');
  const themeToggle = $('theme-toggle');

  const activeTheme = () => document.documentElement.dataset.theme || (systemDark.matches ? 'dark' : 'light');

  function syncThemeToggle() {
    const dark = activeTheme() === 'dark';
    $('theme-label').textContent = dark ? 'Light mode' : 'Dark mode';
    $('theme-icon').setAttribute('d', dark ? SUN : MOON);
    themeToggle.setAttribute('aria-label', dark ? 'Switch to light mode' : 'Switch to dark mode');
  }

  themeToggle.addEventListener('click', () => {
    const next = activeTheme() === 'dark' ? 'light' : 'dark';
    document.documentElement.dataset.theme = next;
    try { localStorage.setItem(THEME_KEY, next); } catch {}
    syncThemeToggle();
  });
  systemDark.addEventListener('change', syncThemeToggle);
  syncThemeToggle();

  // ---- Start ------------------------------------------------------------

  async function boot() {
    showEmpty();
    try {
      await Store.open();
    } catch {
      storageOk = false;
      notify('This browser window is blocking storage, so ideas can’t be saved. Private browsing often does this. Open TuneScrawl in a regular window to keep your ideas.', { error: true });
    }

    const ideas = storageOk ? await refreshLibrary() : [];
    const pending = readPending();
    if (pending && storageOk && !ideas.some((i) => i.id === pending.id)) {
      notify(`Your recording from ${timeOnly(pending.startedAt)} closed before it could be saved, so it’s gone. Ideas save every two seconds while you record.`, { error: true });
    }
    clearPending();

    const drafts = ideas.filter((i) => i.status === 'draft').sort((a, b) => b.updatedAt - a.updatedAt);
    if (drafts.length) {
      const d = drafts[0];
      const extra = drafts.length > 1 ? ` ${drafts.length - 1} more ${drafts.length === 2 ? 'is' : 'are'} marked Interrupted in your ideas.` : '';
      notify(`Recovered an unfinished recording from ${when(d.createdAt)} (${clock(d.duration)}).${extra}`, {
        key: 'draft',
        actions: [
          { label: 'Open draft', run: () => openIdea(d.id) },
          { label: 'Discard', run: () => removeIdea(d, { confirmFirst: false }) },
        ],
      });
    }
  }

  boot();
})();
