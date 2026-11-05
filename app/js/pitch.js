// Monophonic pitch detection (YIN). Works for humming, singing, and single-note instruments.
const Pitch = (() => {
  const WINDOW = 1024;
  const MIN_HZ = 65;    // C2, low male hum
  const MAX_HZ = 1100;  // C6, whistling / high instruments
  const SILENCE_RMS = 0.012;
  const THRESHOLD = 0.15;

  function detect(buf, sampleRate) {
    const n = buf.length;
    let sum = 0;
    for (let i = 0; i < n; i++) sum += buf[i] * buf[i];
    const rms = Math.sqrt(sum / n);
    if (rms < SILENCE_RMS) return { freq: -1, rms };

    const minLag = Math.floor(sampleRate / MAX_HZ);
    const maxLag = Math.min(Math.floor(sampleRate / MIN_HZ), n - WINDOW - 2);

    // Difference function, then cumulative mean normalised difference.
    const cmnd = new Float32Array(maxLag + 2);
    cmnd[0] = 1;
    let running = 0;
    for (let lag = 1; lag <= maxLag + 1; lag++) {
      let s = 0;
      for (let j = 0; j < WINDOW; j++) {
        const x = buf[j] - buf[j + lag];
        s += x * x;
      }
      running += s;
      cmnd[lag] = running ? (s * lag) / running : 1;
    }

    let tau = -1;
    for (let lag = minLag; lag <= maxLag; lag++) {
      if (cmnd[lag] < THRESHOLD) {
        while (lag + 1 <= maxLag && cmnd[lag + 1] < cmnd[lag]) lag++;
        tau = lag;
        break;
      }
    }
    if (tau < 1) return { freq: -1, rms };

    const a = cmnd[tau - 1], b = cmnd[tau], c = cmnd[tau + 1];
    const den = a + c - 2 * b;
    const shift = den ? (a - c) / (2 * den) : 0;
    return { freq: sampleRate / (tau + shift), rms };
  }

  const toMidi = (freq) => 69 + 12 * Math.log2(freq / 440);

  return { detect, toMidi };
})();
