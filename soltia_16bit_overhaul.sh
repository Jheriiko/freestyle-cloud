#!/data/data/com.termux/files/usr/bin/bash
set -e

PROJECT_DIR="$HOME/wind-of-soltia-apk"
OUT_DIR="/sdcard/Download"
mkdir -p "$OUT_DIR" "$PROJECT_DIR/www"
cd "$PROJECT_DIR"

# 1. MOTOR DE AUDIO 16-BIT (Música multi-canal por zona + SFX por capas)
cat << 'JS' > www/audio.js
window.SoltiaAudio = (() => {
  let ctx = null;
  let enabled = true;
  let bgmTimer = null;
  let step = 0;
  let currentZone = 0;

  function init() {
    if (!enabled) return null;
    try {
      if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
      if (ctx.state === "suspended") ctx.resume();
      return ctx;
    } catch (_) { return null; }
  }

  function tone(freq, dur, type = "triangle", vol = 0.04, delay = 0, slideTo = null) {
    const a = init();
    if (!a || !freq) return;
    const t0 = a.currentTime + delay;
    const osc = a.createOscillator();
    const g = a.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, t0);
    if (slideTo) osc.frequency.exponentialRampToValueAtTime(Math.max(30, slideTo), t0 + dur);
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.linearRampToValueAtTime(vol, t0 + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0008, t0 + dur);
    osc.connect(g);
    g.connect(a.destination);
    osc.start(t0);
    osc.stop(t0 + dur + 0.02);
  }

  function noise(dur, filterFreq = 1200, vol = 0.05, filterType = "bandpass") {
    const a = init();
    if (!a) return;
    const bufSize = Math.floor(a.sampleRate * dur);
    const buf = a.createBuffer(1, bufSize, a.sampleRate);
    const data = buf.getChannelData(0);
    for (let i = 0; i < bufSize; i++) data[i] = Math.random() * 2 - 1;
    const src = a.createBufferSource();
    src.buffer = buf;
    const filt = a.createBiquadFilter();
    filt.type = filterType;
    filt.frequency.value = filterFreq;
    const g = a.createGain();
    g.gain.setValueAtTime(vol, a.currentTime);
    g.gain.exponentialRampToValueAtTime(0.001, a.currentTime + dur);
    src.connect(filt);
    filt.connect(g);
    g.connect(a.destination);
    src.start();
  }

  // Patrones musicales 16-bit (frecuencias en Hz)
  const SONGS = [
    // 0: Aldea Soltia (Pastoral cálido)
    { tempo: 210, lead: [523, 0, 659, 784, 659, 0, 587, 523, 440, 0, 523, 659, 587, 0, 0, 0],
                  bass: [131, 0, 196, 0, 165, 0, 196, 0, 110, 0, 165, 0, 147, 0, 196, 0] },
    // 1: Bosque de los Susurros (Aventura mística)
    { tempo: 175, lead: [330, 392, 494, 392, 523, 494, 392, 330, 294, 349, 440, 349, 494, 440, 392, 0],
                  bass: [82, 0, 82, 123, 98, 0, 98, 147, 73, 0, 73, 110, 98, 0, 123, 0] },
    // 2: Ruinas Antiguas (Solemne épico)
    { tempo: 185, lead: [294, 0, 440, 415, 392, 0, 349, 330, 294, 349, 440, 523, 494, 0, 440, 0],
                  bass: [73, 73, 110, 0, 65, 65, 98, 0, 58, 58, 87, 0, 82, 0, 110, 0] },
    // 3: Caverna Volcánica (Tensión y batalla)
    { tempo: 140, lead: [220, 233, 220, 330, 220, 233, 262, 247, 220, 330, 349, 330, 294, 262, 247, 233],
                  bass: [55, 55, 110, 55, 55, 55, 110, 55, 49, 49, 98, 49, 65, 65, 62, 58] }
  ];

  function startBgm(zoneIdx = 0) {
    currentZone = zoneIdx % SONGS.length;
    if (bgmTimer) clearInterval(bgmTimer);
    step = 0;
    const song = SONGS[currentZone];
    bgmTimer = setInterval(() => {
      if (!enabled || !ctx || ctx.state !== "running") return;
      const idx = step % 16;
      const l = song.lead[idx];
      const b = song.bass[idx];
      if (l) tone(l, song.tempo / 950, "triangle", 0.024);
      if (b) tone(b, song.tempo / 800, "sawtooth", 0.018);
      if (idx % 4 === 0 && currentZone >= 1) noise(0.03, 3000, 0.012, "highpass");
      step++;
    }, song.tempo);
  }

  return {
    init,
    startBgm,
    toggle() {
      enabled = !enabled;
      if (enabled) { init(); tone(659, 0.09, "triangle", 0.05); }
      return enabled;
    },
    isEnabled: () => enabled,
    swordSlash(heavy = false) {
      noise(heavy ? 0.16 : 0.1, heavy ? 1800 : 2600, heavy ? 0.08 : 0.055, "bandpass");
      tone(heavy ? 320 : 480, 0.09, "sawtooth", 0.045, 0, 95);
    },
    magicCast(elemIdx) {
      if (elemIdx === 0) { // Ignis
        noise(0.22, 650, 0.08, "lowpass");
        tone(180, 0.2, "sawtooth", 0.05, 0, 420);
      } else if (elemIdx === 1) { // Undine
        [880, 1175, 1568, 2093].forEach((n, i) => tone(n, 0.11, "sine", 0.045, i * 0.035));
      } else if (elemIdx === 2) { // Sylph
        noise(0.18, 3200, 0.06, "bandpass");
        tone(620, 0.15, "triangle", 0.045, 0, 1100);
      } else { // Gnome
        noise(0.24, 240, 0.1, "lowpass");
        tone(110, 0.22, "square", 0.06, 0, 45);
      }
    },
    hitEnemy(boss = false) {
      noise(0.07, 900, 0.05, "lowpass");
      tone(boss ? 140 : 210, 0.08, "square", 0.05, 0, 65);
    },
    playerHurt() {
      noise(0.14, 500, 0.08, "lowpass");
      tone(175, 0.18, "sawtooth", 0.07, 0, 58);
    },
    fanfare(notes = [523, 659, 784, 1046]) {
      notes.forEach((n, i) => tone(n, 0.12, "triangle", 0.06, i * 0.065));
    },
    step(zoneIdx) {
      const freq = zoneIdx === 0 ? 900 : (zoneIdx === 1 ? 1600 : 1200);
      noise(0.025, freq, 0.015, "bandpass");
    }
  };
})();
JS

# 2. MOTOR GRÁFICO 16-BIT (Tilesets con relieve, iluminación, sprites 48x48 y arquitectura JRPG)
cat << 'JS' > www/art.js
window.SoltiaArt = (() => {
  const cache = {};
  function mk(w, h) {
    const c = document.createElement("canvas");
    c.width = w; c.height = h;
    return c;
  }

  function shade(hex, f) {
    const n = parseInt(hex.slice(1), 16);
    const ch = s => Math.max(0, Math.min(255, Math.round(((n >> s) & 255) * f)));
    return `rgb(${ch(16)},${ch(8)},${ch(0)})`;
  }

  function outline(c, color = "#120c18") {
    const g = c.getContext("2d"), { width: w, height: h } = c;
    const src = g.getImageData(0, 0, w, h).data;
    const solid = (x, y) => x >= 0 && y >= 0 && x < w && y < h && src[(y * w + x) * 4 + 3] > 0;
    g.fillStyle = color;
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        if (!solid(x, y) && (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1))) {
          g.fillRect(x, y, 1, 1);
        }
      }
    }
  }

  function painter(g) {
    return {
      r(x, y, w, h, c) { g.fillStyle = c; g.fillRect(Math.round(x), Math.round(y), Math.round(w), Math.round(h)); },
      px(x, y, c) { g.fillStyle = c; g.fillRect(Math.round(x), Math.round(y), 1, 1); },
      gradV(x, y, w, h, c1, c2) {
        const gr = g.createLinearGradient(0, y, 0, y + h);
        gr.addColorStop(0, c1); gr.addColorStop(1, c2);
        g.fillStyle = gr; g.fillRect(x, y, w, h);
      },
      e(cx, cy, rx, ry, c) {
        g.fillStyle = c;
        for (let y = -ry; y <= ry; y++) {
          const w = Math.round(rx * Math.sqrt(Math.max(0, 1 - (y * y) / ((ry + 0.5) * (ry + 0.5)))));
          g.fillRect(cx - w, cy + y, w * 2, 1);
        }
      }
    };
  }

  function sprite(key, w, h, fn, addOutline = true) {
    if (!cache[key]) {
      const c = mk(w, h);
      fn(painter(c.getContext("2d")), c.getContext("2d"));
      if (addOutline) outline(c);
      cache[key] = c;
    }
    return cache[key];
  }

  // Héroe 48x48 con rampa de 5 tonos, capa fluida, hombreras biseladas y arma detallada
  function hero(cls, frame, attacking = false) {
    const palettes = [
      { armor: "#3b82f6", cape: "#dc2626", hair: "#fbbf24", trim: "#fde047", blade: "#f8fafc" },
      { armor: "#16a34a", cape: "#eab308", hair: "#92400e", trim: "#fef08a", blade: "#cffafe" },
      { armor: "#7e22ce", cape: "#0284c7", hair: "#e2e8f0", trim: "#67e8f9", blade: "#f0abfc" }
    ];
    const pal = palettes[cls];
    return sprite(`hero16_${cls}_${frame}_${attacking ? 1 : 0}`, 48, 48, p => {
      const A0 = shade(pal.armor, 0.45), A1 = shade(pal.armor, 0.72), A2 = pal.armor, A3 = shade(pal.armor, 1.32), A4 = shade(pal.armor, 1.65);
      const C0 = shade(pal.cape, 0.45), C1 = shade(pal.cape, 0.72), C2 = pal.cape, C3 = shade(pal.cape, 1.28);
      const step = [0, 3, 0, -3][frame];
      const bob = frame % 2;

      // Capa con pliegues y movimiento
      p.r(10, 19 + bob, 14, 18, C0);
      p.r(11, 19 + bob, 12, 16, C2);
      p.r(11, 19 + bob, 12, 2, C3);
      p.r(8 - (frame % 2), 27 + bob, 7, 11, C1);
      p.r(9 - (frame % 2), 28 + bob, 4, 9, C2);
      p.r(14, 22 + bob, 2, 14, C0);
      p.r(19, 23 + bob, 2, 13, C1);

      // Piernas con grebas metálicas
      p.r(17 + step, 33, 5, 8, "#2e2438");
      p.r(18 + step, 33, 2, 8, "#4c3d5c");
      p.r(25 - step, 33, 5, 8, "#382c45");
      p.r(26 - step, 33, 2, 8, "#5d4b70");

      // Botas con puntera iluminada
      p.r(16 + step, 40, 7, 5, "#4a2816");
      p.r(16 + step, 40, 7, 2, "#7c4526");
      p.r(21 + step, 40, 2, 1, "#a86238");
      p.r(24 - step, 40, 7, 5, "#5c331d");
      p.r(24 - step, 40, 7, 2, "#945330");
      p.r(29 - step, 40, 2, 1, "#bf7245");

      // Coraza pectoral esculpida
      p.r(16, 20 + bob, 15, 14, A2);
      p.r(16, 20 + bob, 4, 14, A1);
      p.r(16, 31 + bob, 15, 3, A0);
      p.r(20, 21 + bob, 7, 7, A3);
      p.r(22, 22 + bob, 3, 4, A4);
      // Cinturón y hebilla dorada
      p.r(16, 30 + bob, 15, 3, "#3e2212");
      p.r(17, 30 + bob, 13, 1, "#6e3e22");
      p.r(22, 30 + bob, 3, 3, pal.trim);
      p.r(22, 30 + bob, 1, 1, "#ffffff");

      // Hombreras articuladas
      p.r(13, 20 + bob, 6, 6, A3);
      p.r(14, 20 + bob, 4, 2, A4);
      p.r(13, 25 + bob, 6, 1, A0);
      p.r(28, 20 + bob, 6, 6, A3);
      p.r(29, 20 + bob, 4, 2, A4);
      p.r(28, 25 + bob, 6, 1, A0);

      // Cabeza y rostro estilo JRPG
      p.r(16, 9 + bob, 16, 12, "#f8cba6");
      p.r(16, 18 + bob, 16, 3, "#d6956f");
      p.r(16, 9 + bob, 3, 12, "#e3a77d");
      // Ojos expresivos
      p.r(26, 13 + bob, 3, 4, "#1e132b");
      p.r(26, 13 + bob, 1, 2, "#ffffff");
      p.r(28, 16 + bob, 1, 1, "#60a5fa");

      // Cabello y adorno por clase
      const H0 = shade(pal.hair, 0.65), H1 = pal.hair, H2 = shade(pal.hair, 1.3);
      p.r(15, 4 + bob, 18, 6, H1);
      p.r(14, 7 + bob, 7, 11, H1);
      p.r(18, 3 + bob, 10, 2, H2);
      p.r(28, 8 + bob, 5, 3, H2);
      p.r(14, 14 + bob, 3, 5, H0);
      if (cls === 0) {
        p.r(15, 8 + bob, 18, 3, "#b91c1c");
        p.r(16, 8 + bob, 16, 1, "#f87171");
        p.r(11, 9 + bob, 4, 4, "#991b1b");
      } else if (cls === 1) {
        p.r(17, 3 + bob, 4, 4, "#facc15");
        p.r(18, 3 + bob, 2, 2, "#fef9c3");
        p.r(18, 7 + bob, 12, 2, "#eab308");
      } else {
        p.r(22, 5 + bob, 3, 3, "#38bdf8");
        p.r(22, 5 + bob, 1, 1, "#ffffff");
      }

      // Arma (en reposo o en tajo frontal)
      if (!attacking) {
        if (cls === 0) {
          p.r(36, 4 + bob, 4, 24, pal.blade);
          p.r(36, 5 + bob, 2, 22, "#ffffff");
          p.r(39, 6 + bob, 1, 21, "#64748b");
          p.r(37, 2 + bob, 2, 2, "#ffffff");
          p.r(33, 28 + bob, 10, 3, pal.trim);
          p.r(36, 31 + bob, 4, 5, "#5c331d");
        } else if (cls === 1) {
          p.r(37, 8 + bob, 3, 34, "#854d0e");
          p.r(37, 8 + bob, 1, 34, "#ca8a04");
          p.r(35, 2 + bob, 7, 7, pal.blade);
          p.r(36, 2 + bob, 2, 7, "#ffffff");
          p.r(37, 0 + bob, 3, 2, "#ffffff");
          p.r(33, 10 + bob, 4, 4, "#dc2626");
        } else {
          p.r(36, 6 + bob, 4, 22, pal.blade);
          p.r(37, 4 + bob, 2, 24, "#ffffff");
          p.r(33, 28 + bob, 10, 3, "#38bdf8");
          p.r(36, 31 + bob, 4, 5, "#3b0764");
        }
        p.r(32, 27 + bob, 5, 4, "#f8cba6");
      } else {
        // Pose de ataque extendida hacia adelante
        p.r(31, 22 + bob, 6, 4, "#f8cba6");
        p.r(35, 19 + bob, 3, 10, pal.trim);
        p.r(38, 21 + bob, 10, 5, pal.blade);
        p.r(38, 21 + bob, 10, 2, "#ffffff");
      }
    });
  }

  // NPCs de Aldea Soltia (Herrero, Posadera, Anciano)
  function npc(type, frame) {
    return sprite(`npc16_${type}_${frame}`, 40, 44, p => {
      const bob = frame % 2;
      if (type === 0) { // Herrero
        p.r(12, 18 + bob, 16, 16, "#78350f");
        p.r(14, 19 + bob, 12, 14, "#92400e");
        p.r(13, 8 + bob, 14, 10, "#eab38f");
        p.r(12, 6 + bob, 16, 4, "#475569");
        p.r(13, 15 + bob, 14, 4, "#334155");
        p.r(13, 34, 5, 8, "#1e293b");
        p.r(22, 34, 5, 8, "#1e293b");
        // Martillo
        p.r(30, 14 - bob * 3, 3, 14, "#713f12");
        p.r(27, 11 - bob * 3, 9, 5, "#94a3b8");
        p.r(28, 11 - bob * 3, 7, 1, "#f8fafc");
      } else if (type === 1) { // Posadera
        p.r(11, 18 + bob, 18, 19, "#2563eb");
        p.r(14, 20 + bob, 12, 17, "#f8fafc");
        p.r(13, 8 + bob, 14, 10, "#fbd3b6");
        p.r(11, 5 + bob, 18, 7, "#b45309");
        p.r(12, 4 + bob, 16, 2, "#fef08a");
        p.r(14, 37, 4, 5, "#78350f");
        p.r(22, 37, 4, 5, "#78350f");
      } else { // Anciano Sabio
        p.r(10, 17 + bob, 20, 22, "#15803d");
        p.r(12, 18 + bob, 16, 20, "#16a34a");
        p.r(18, 18 + bob, 4, 20, "#fef08a");
        p.r(13, 7 + bob, 14, 10, "#f5c29b");
        p.r(12, 14 + bob, 16, 11, "#f1f5f9"); // Barba larga
        p.r(11, 4 + bob, 18, 4, "#e2e8f0");
        // Báculo rúnico
        p.r(32, 8 + bob, 3, 32, "#854d0e");
        p.r(31, 5 + bob, 5, 5, "#38bdf8");
        p.r(32, 6 + bob, 2, 2, "#ffffff");
      }
    });
  }

  // Enemigos y Jefes 48x48 con mayor detalle anatómico
  function enemy(zone, boss, frame) {
    return sprite(`enemy16_${zone}_${boss ? 1 : 0}_${frame}`, 48, 48, p => {
      const f = frame % 2;
      if (zone === 1) { // Lobo sombrío / Alfa
        const B = boss ? "#581c87" : "#57534e", D = shade(B, 0.55), L = shade(B, 1.45);
        p.e(27, 29 + f, 15, 9, B);
        p.e(27, 25 + f, 12, 3, L);
        p.e(28, 34 + f, 10, 3, L);
        [[15, 0], [21, 1], [32, 0], [38, 1]].forEach(([x, k]) => p.r(x, 35, 4, 9 - ((k + f) % 2), k ? B : D));
        p.r(41, 18 + f, 4, 11, D);
        p.r(42, 13 + f, 5, 6, L);
        p.e(13, 21 + f, 9, 7, B);
        p.r(2, 23 + f, 9, 6, L);
        p.r(2, 23 + f, 3, 3, "#111");
        p.r(10, 9 + f, 4, 8, D);
        p.r(17, 9 + f, 4, 8, L);
        p.r(10, 18 + f, 3, 3, "#ef4444");
        p.px(10, 18 + f, "#ffffff");
        p.r(4, 29 + f, 2, 3, "#ffffff");
        p.r(9, 29 + f, 2, 3, "#ffffff");
        if (boss) {
          for (let x = 18; x < 38; x += 4) p.r(x, 16 + f, 3, 4, "#c084fc");
        }
      } else if (zone === 2) { // Caballero Esqueleto / Rey Liche
        const B = "#f1f5f9", D = "#94a3b8", L = "#ffffff";
        p.e(24, 13 + f, 10, 9, B);
        p.e(23, 8 + f, 7, 3, L);
        p.r(18, 21 + f, 12, 4, B);
        p.r(18, 12 + f, 4, 4, "#0f172a");
        p.r(27, 12 + f, 4, 4, "#0f172a");
        p.r(19, 13 + f, 2, 2, "#22d3ee");
        p.r(28, 13 + f, 2, 2, "#22d3ee");
        p.r(22, 25 + f, 4, 12, D);
        [26, 29, 32].forEach(y => p.r(16, y + f, 16, 2, L));
        p.r(12, 26 + f, 3, 11, B);
        p.r(33, 26 + f, 3, 11, B);
        p.r(18, 36, 3, 9, B);
        p.r(27, 36, 3, 9, B);
        // Alabarda / Espada oxidada
        p.r(38, 12 + f, 3, 28, "#78350f");
        p.r(35, 9 + f, 9, 8, "#cbd5e1");
        p.r(36, 9 + f, 7, 2, "#ffffff");
        if (boss) {
          p.r(14, 3 + f, 20, 4, "#facc15");
          [14, 23, 32].forEach(x => p.r(x, f, 3, 3, "#fef08a"));
          p.r(12, 24 + f, 24, 5, "#6b21a8");
        }
      } else { // Demonio de Lava / Señor Ígneo
        const B = boss ? "#991b1b" : "#ea580c", D = shade(B, 0.55), L = "#fbbf24";
        p.r(3, 13 + f * 2, 12, 14, D);
        p.r(5, 15 + f * 2, 8, 8, B);
        p.r(33, 13 + f * 2, 12, 14, D);
        p.r(35, 15 + f * 2, 8, 8, B);
        p.e(24, 30 + f, 11, 10, B);
        p.e(24, 16 + f, 9, 7, B);
        p.e(24, 31 + f, 5, 6, L);
        p.e(24, 32 + f, 2, 3, "#fef9c3");
        p.r(12, 4 + f, 4, 9, "#fef3c7");
        p.r(32, 4 + f, 4, 9, "#fef3c7");
        p.r(18, 15 + f, 4, 3, "#fef08a");
        p.r(27, 15 + f, 4, 3, "#fef08a");
        p.r(16, 39, 5, 7, D);
        p.r(28, 39, 5, 7, D);
      }
    });
  }

  // Casas JRPG 72x68 con tejados de teja y ventanas iluminadas
  function house(roof, icon) {
    return sprite(`house16_${icon}`, 72, 68, p => {
      // Chimenea
      p.r(52, 8, 8, 18, "#78716c");
      p.r(50, 6, 12, 4, "#a8a29e");
      // Fachada de entramado
      p.r(10, 32, 52, 31, "#f3e5c2");
      p.r(10, 32, 52, 5, "#c4ab7e");
      p.r(10, 32, 4, 31, "#5c3a21");
      p.r(58, 32, 4, 31, "#5c3a21");
      p.r(34, 32, 4, 31, "#5c3a21");
      // Tejado escalonado
      for (let i = 0; i < 26; i++) {
        const col = i % 4 === 3 ? shade(roof, 0.58) : (i % 4 === 0 ? shade(roof, 1.25) : roof);
        p.r(31 - i, 7 + i, 10 + i * 2, 1, col);
      }
      p.r(4, 33, 64, 3, shade(roof, 0.45));
      // Puerta
      p.r(30, 44, 12, 19, "#6d3b1e");
      p.r(32, 46, 8, 17, "#9a562d");
      p.r(38, 54, 2, 2, "#fde047");
      // Ventanas cálidas
      [16, 46].forEach(x => {
        p.r(x, 40, 10, 10, "#fde047");
        p.r(x + 1, 41, 3, 3, "#fefce8");
        p.r(x + 4, 40, 2, 10, "#5c3a21");
        p.r(x, 44, 10, 2, "#5c3a21");
      });
      // Cartel emblema
      p.r(29, 20, 14, 10, "#451a03");
      p.r(30, 21, 12, 8, "#78350f");
      if (icon === 0) { p.r(32, 24, 8, 2, "#f8fafc"); p.r(35, 26, 2, 3, "#cbd5e1"); }
      else if (icon === 1) { p.r(35, 22, 2, 2, "#fff"); p.r(33, 24, 6, 4, "#ef4444"); }
      else { p.r(35, 22, 2, 5, "#fde047"); p.r(35, 28, 2, 1, "#fde047"); }
    });
  }

  function tree(zone) {
    return sprite(`tree16_${zone}`, 48, 56, p => {
      if (zone === 3) {
        p.e(24, 42, 18, 12, "#291d1e");
        p.e(21, 36, 12, 9, "#442f30");
        p.r(26, 38, 3, 10, "#f97316");
        p.r(28, 45, 7, 3, "#facc15");
        return;
      }
      if (zone === 2) {
        p.r(16, 14, 16, 36, "#94a3b8");
        p.r(16, 14, 5, 36, "#64748b");
        p.r(28, 14, 3, 36, "#cbd5e1");
        p.r(12, 48, 24, 6, "#64748b");
        p.r(15, 42, 9, 5, "#4d7c0f");
        return;
      }
      p.r(20, 35, 8, 18, "#5c3a21");
      p.r(20, 35, 3, 18, "#3f2614");
      p.r(15, 51, 18, 3, "#3f2614");
      p.e(24, 26, 20, 14, "#14532d");
      p.e(22, 20, 16, 12, "#15803d");
      p.e(20, 13, 11, 8, "#22c55e");
      [[14, 10], [23, 8], [11, 20], [29, 18], [18, 26]].forEach(([x, y]) => p.r(x, y, 4, 2, "#86efac"));
    });
  }

  function chest(open) {
    return sprite(`chest16_${open ? 1 : 0}`, 24, 22, p => {
      p.r(2, 10, 20, 10, "#78350f");
      p.r(3, 11, 18, 2, "#b45309");
      if (open) { p.r(2, 3, 20, 5, "#5c280b"); p.r(3, 9, 18, 2, "#1c0d04"); }
      else { p.r(2, 5, 20, 5, "#b45309"); p.r(4, 4, 16, 2, "#d97706"); }
      p.r(6, open ? 11 : 4, 2, open ? 9 : 16, "#facc15");
      p.r(16, open ? 11 : 4, 2, open ? 9 : 16, "#facc15");
      if (!open) p.r(11, 10, 3, 5, "#fef08a");
    });
  }

  // Fondo cacheado con tileset texturizado y degradado atmosférico
  let bg = null, bgKey = "";
  function background(zi, cw, ch) {
    const key = `${zi}_${cw}_${ch}`;
    if (key === bgKey) return bg;
    const S = 3, w = Math.ceil(cw / S), h = Math.ceil(ch / S);
    bg = mk(w, h); bgKey = key;
    const g = bg.getContext("2d");
    const p = painter(g);
    let seed = 101 + zi * 1301;
    const rnd = n => { seed = (seed * 16807) % 2147483647; return seed % n; };

    const palettes = [
      { top: "#3b7a3e", bot: "#2b5c2e", tile: "#488f4b", path: "#cfa86e", pathEdge: "#a6804b" },
      { top: "#1e462a", bot: "#132e1b", tile: "#295c38", path: "#7c5c38", pathEdge: "#594024" },
      { top: "#57534e", bot: "#3f3b37", tile: "#6b665f", path: "#9c9488", pathEdge: "#787166" },
      { top: "#3b1713", bot: "#240c0a", tile: "#52211b", path: "#7c3f2e", pathEdge: "#54271b" }
    ][zi];

    p.gradV(0, 0, w, h, palettes.top, palettes.bot);

    // Patrón de baldosas / textura orgánica
    for (let y = 18; y < h; y += 12) {
      for (let x = 0; x < w; x += 12) {
        if ((x + y) % 24 === 0) p.r(x, y, 10, 10, palettes.tile);
        if (zi === 2) { // Juntas de piedra en Ruinas
          p.r(x, y, 12, 1, palettes.pathEdge);
          p.r(x, y, 1, 12, palettes.pathEdge);
        }
      }
    }

    // Sendero principal con borde sombreado y piedras
    const mid = Math.round(h * 0.54);
    for (let x = 0; x < w; x++) {
      const o = Math.round(Math.sin(x / 18) * 3);
      p.r(x, mid + o - 9, 1, 19, palettes.pathEdge);
      p.r(x, mid + o - 7, 1, 15, palettes.path);
      if (x % 5 === 0) p.px(x, mid + o - 5, shade(palettes.path, 1.18));
    }

    // Detalles ambientales (flores, musgo, grietas de lava)
    for (let i = 0; i < (w * h) / 420; i++) {
      const x = rnd(w), y = 20 + rnd(h - 24);
      if (Math.abs(y - mid) < 12) continue;
      if (zi < 2) {
        p.r(x, y, 1, 3, palettes.tile);
        if (i % 3 === 0) p.px(x, y - 1, ["#fef08a", "#f472b6", "#ffffff"][rnd(3)]);
      } else if (zi === 3 && i % 2 === 0) {
        p.e(x, y, 6 + rnd(5), 2, "#9a3412");
        p.e(x, y, 3, 1, "#facc15");
      }
    }
    return bg;
  }

  return { hero, npc, enemy, house, tree, chest, background };
})();
JS

# 3. MOTOR PRINCIPAL DEL JUEGO (Efectos elementales únicos, Jefes con proyectiles, rayos de sol y ceniza)
cat << 'JS' > www/game.js
(() => {
  const canvas = document.getElementById("gameCanvas");
  const ctx = canvas.getContext("2d");
  const Art = window.SoltiaArt;
  const Sfx = window.SoltiaAudio;

  function resize() {
    canvas.width = window.innerWidth;
    canvas.height = window.innerHeight;
    ctx.imageSmoothingEnabled = false;
  }
  window.addEventListener("resize", resize);
  resize();

  const CLASSES = [
    { name: "Caballero Espada", hp: 175, mp: 70, atk: 27, def: 16, spd: 3.2, color: "#3b82f6" },
    { name: "Lancero del Viento", hp: 150, mp: 85, atk: 30, def: 12, spd: 3.8, color: "#16a34a" },
    { name: "Espadachín Místico", hp: 135, mp: 120, atk: 25, def: 11, spd: 3.5, color: "#9333ea" }
  ];

  const GUARDIANS = [
    { name: "Ignis (Fuego)", color: "#f97316", bonusAtk: 9 },
    { name: "Undine (Agua)", color: "#38bdf8", bonusAtk: 7 },
    { name: "Sylph (Viento)", color: "#4ade80", bonusAtk: 8 },
    { name: "Gnome (Tierra)", color: "#eab308", bonusAtk: 9 }
  ];

  const ZONES = [
    { name: "Aldea Soltia", safe: true },
    { name: "Bosque de los Susurros", safe: false },
    { name: "Ruinas Antiguas", safe: false },
    { name: "Caverna Volcánica", safe: false }
  ];

  let state = "SELECT";
  let selectedClass = 0;
  let veteranMode = false;

  const player = {
    x: 150, y: 220, w: 54, h: 54,
    dirX: 1, dirY: 0, walkFrame: 0,
    lv: 1, exp: 0, nextExp: 50,
    hp: 175, maxHp: 175, mp: 70, maxMp: 70,
    atk: 27, def: 16, spd: 3.2, weaponLv: 0,
    gold: 200, potions: 3, ores: 2,
    fury: 0, guardianIdx: 0, zoneIdx: 0,
    chapter: 1, kills: 0, atkTimer: 0, atkRadius: 74, invuln: 0
  };

  let enemies = [];
  let projectiles = [];
  let chest = null;
  let floats = [];
  let particles = [];
  let ambient = [];
  let shockwaves = [];
  let screenShake = 0;
  let bannerText = "";
  let bannerTimer = 0;
  const keys = {};

  function initAmbient() {
    ambient = [];
    for (let i = 0; i < 28; i++) {
      ambient.push({
        x: Math.random() * canvas.width,
        y: Math.random() * canvas.height,
        vx: (Math.random() - 0.5) * 0.6,
        vy: player.zoneIdx === 3 ? -0.8 - Math.random() * 0.8 : -0.25 + Math.random() * 0.5,
        size: 2 + Math.floor(Math.random() * 3),
        phase: Math.random() * Math.PI * 2
      });
    }
  }

  function addShake(n) { screenShake = Math.max(screenShake, n); }
  function addWave(x, y, maxR, color) { shockwaves.push({ x, y, r: 10, maxR, color, life: 18, maxLife: 18 }); }
  function showBanner(text, frames = 115) { bannerText = text; bannerTimer = frames; }
  function addFloat(x, y, text, color = "#fff") { floats.push({ x, y, text, color, life: 52 }); }

  function saveProgress() {
    try {
      localStorage.setItem("soltia_save_v3", JSON.stringify({
        selectedClass, lv: player.lv, exp: player.exp, nextExp: player.nextExp,
        hp: player.hp, maxHp: player.maxHp, mp: player.mp, maxMp: player.maxMp,
        atk: player.atk, def: player.def, weaponLv: player.weaponLv,
        gold: player.gold, potions: player.potions, ores: player.ores,
        fury: player.fury, guardianIdx: player.guardianIdx, zoneIdx: player.zoneIdx,
        chapter: player.chapter, kills: player.kills
      }));
    } catch (_) {}
  }

  function loadProgress() {
    try {
      const raw = localStorage.getItem("soltia_save_v3");
      if (!raw) return false;
      const d = JSON.parse(raw);
      selectedClass = CLASSES[d.selectedClass] ? d.selectedClass : 0;
      const c = CLASSES[selectedClass];
      Object.assign(player, c, d);
      return true;
    } catch (_) { return false; }
  }

  function setupZone() {
    enemies = [];
    projectiles = [];
    chest = null;
    initAmbient();
    const z = ZONES[player.zoneIdx];
    showBanner(`Cap.${player.chapter} — ${z.name}`, 105);
    Sfx.startBgm(player.zoneIdx);
    if (z.safe) return;

    chest = { x: canvas.width * 0.74, y: canvas.height * 0.28, opened: false };
    const count = 3 + player.zoneIdx * 2;
    for (let i = 0; i < count; i++) {
      const isBoss = i === count - 1;
      const maxHp = (60 + player.zoneIdx * 42) * (isBoss ? 3.1 : 1);
      enemies.push({
        x: canvas.width * 0.45 + Math.random() * (canvas.width * 0.4),
        y: 95 + Math.random() * (canvas.height - 185),
        w: isBoss ? 72 : 48,
        h: isBoss ? 72 : 48,
        hp: maxHp, maxHp,
        atk: 12 + player.zoneIdx * 6 + (isBoss ? 9 : 0),
        spd: isBoss ? 1.55 : 1.8 + Math.random() * 0.45,
        boss: isBoss,
        hitFlash: 0,
        slowTimer: 0,
        telegraph: 0,
        cd: 55 + Math.floor(Math.random() * 45)
      });
    }
  }

  function startGame(idx, useSave = false) {
    Sfx.init();
    selectedClass = idx;
    const c = CLASSES[idx];
    if (useSave && loadProgress()) {
      player.x = 120;
      player.y = canvas.height * 0.54;
      state = "PLAY";
      setupZone();
      Sfx.fanfare([523, 659, 784, 1046]);
      return;
    }
    Object.assign(player, c, {
      x: 120, y: canvas.height * 0.54,
      lv: 1, exp: 0, nextExp: 50,
      hp: c.hp, maxHp: c.hp, mp: c.mp, maxMp: c.mp,
      weaponLv: 0, gold: 200, potions: 3, ores: 2,
      fury: 0, guardianIdx: 0, zoneIdx: 0,
      chapter: 1, kills: 0, atkTimer: 0, invuln: 0
    });
    state = "PLAY";
    setupZone();
    Sfx.fanfare([440, 554, 659, 880]);
  }

  function getVillageStations() {
    return [
      { cx: canvas.width * 0.26, cy: canvas.height * 0.35, roof: "#dc2626", label: "FORJA", icon: 0 },
      { cx: canvas.width * 0.51, cy: canvas.height * 0.35, roof: "#2563eb", label: "POSADA", icon: 1 },
      { cx: canvas.width * 0.76, cy: canvas.height * 0.35, roof: "#16a34a", label: "ANCIANO", icon: 2 }
    ];
  }

  function interactVillageOrChest() {
    if (state !== "PLAY") return false;
    const z = ZONES[player.zoneIdx];
    const px = player.x + player.w / 2;
    const py = player.y + player.h / 2;

    if (z.safe) {
      const st = getVillageStations();
      if (Math.hypot(px - st[0].cx, py - st[0].cy) < 96) {
        const cost = (player.weaponLv + 1) * 50;
        if (player.weaponLv < 9 && (veteranMode || (player.gold >= cost && player.ores >= 1))) {
          if (!veteranMode) { player.gold -= cost; player.ores--; }
          player.weaponLv++;
          Sfx.fanfare([587, 784, 988, 1175]);
          addWave(st[0].cx, st[0].cy, 72, "#facc15");
          addFloat(px, player.y - 16, `Herrero: ¡Arma +${player.weaponLv}!`, "#fde047");
          saveProgress();
        } else {
          addFloat(px, player.y - 16, `Forja pide ${cost}G + 1 Mineral`, "#fca5a5");
        }
        return true;
      }
      if (Math.hypot(px - st[1].cx, py - st[1].cy) < 96) {
        player.hp = player.maxHp;
        player.mp = player.maxMp;
        if (player.gold >= 30) {
          player.gold -= 30;
          player.potions++;
          addFloat(px, player.y - 16, "HP/MP llenos + 1 Poción (-30G)", "#5eead4");
        } else {
          addFloat(px, player.y - 16, "Descanso en posada: HP/MP llenos", "#5eead4");
        }
        Sfx.fanfare([523, 659, 784]);
        addWave(px, py, 60, "#5eead4");
        saveProgress();
        return true;
      }
      if (Math.hypot(px - st[2].cx, py - st[2].cy) < 96) {
        Sfx.fanfare([494, 659, 740]);
        showBanner("Anciano: Cruza al este hacia el Bosque y derrota al Jefe", 130);
        addFloat(px, player.y - 16, "¡Bendición del Viento!", "#fef08a");
        return true;
      }
    }

    if (chest && !chest.opened && Math.hypot(px - (chest.x + 22), py - (chest.y + 22)) < 80) {
      chest.opened = true;
      const bonusGold = 65 + player.zoneIdx * 40;
      player.gold += bonusGold;
      player.ores += 1;
      player.potions += 1;
      Sfx.fanfare([587, 740, 880, 1175]);
      addWave(chest.x + 20, chest.y + 18, 66, "#facc15");
      addFloat(chest.x + 20, chest.y - 12, `¡Cofre! +${bonusGold}G +1 Min +1 Poc`, "#fde047");
      saveProgress();
      return true;
    }
    return false;
  }

  function performAttack(mult = 1, radius = 74, mpCost = 0) {
    if (state !== "PLAY") return;
    if (interactVillageOrChest() && mult === 1) return;

    if (mpCost > 0 && !veteranMode) {
      if (player.mp < mpCost) {
        addFloat(player.x + 27, player.y - 14, "Sin MP", "#fca5a5");
        return;
      }
      player.mp -= mpCost;
    }

    player.atkTimer = 12;
    player.atkRadius = radius;
    const g = GUARDIANS[player.guardianIdx];
    const dmgBase = (player.atk + g.bonusAtk + player.weaponLv * 8) * mult * (veteranMode ? 5 : 1);

    if (mult > 1) {
      Sfx.magicCast(player.guardianIdx);
      addWave(player.x + player.w / 2, player.y + player.h / 2, radius * 0.9, g.color);
      addShake(mult >= 4 ? 10 : 5);
    } else {
      Sfx.swordSlash(false);
      addShake(2);
    }

    const pCount = mult >= 4 ? 30 : (mult > 1 ? 20 : 12);
    for (let i = 0; i < pCount; i++) {
      const ang = Math.random() * Math.PI * 2;
      const spd = (mult >= 4 ? 5 : 2.5) + Math.random() * 4.5;
      particles.push({
        x: player.x + player.w / 2,
        y: player.y + player.h / 2,
        vx: Math.cos(ang) * spd,
        vy: Math.sin(ang) * spd,
        color: i % 3 === 0 ? "#ffffff" : g.color,
        life: 18 + Math.floor(Math.random() * 10)
      });
    }

    let hitAny = false;
    enemies.forEach(e => {
      const dx = (e.x + e.w / 2) - (player.x + player.w / 2);
      const dy = (e.y + e.h / 2) - (player.y + player.h / 2);
      if (Math.hypot(dx, dy) <= radius + e.w / 2) {
        hitAny = true;
        const dmg = Math.max(1, Math.round(dmgBase + Math.random() * 8));
        e.hp -= dmg;
        e.hitFlash = 8;
        if (mult > 1 && player.guardianIdx === 1) e.slowTimer = 90; // Undine ralentiza
        if (mult > 1 && player.guardianIdx === 2) { e.x += (dx / (Math.hypot(dx, dy) || 1)) * 26; } // Sylph empuja
        player.fury = Math.min(100, player.fury + 16);
        addWave(e.x + e.w / 2, e.y + e.h / 2, e.boss ? 62 : 40, g.color);
        addFloat(e.x + e.w / 2, e.y - 10, `-${dmg}`, g.color);
      }
    });

    if (hitAny) Sfx.hitEnemy(false);

    enemies = enemies.filter(e => {
      if (e.hp <= 0) {
        Sfx.fanfare(e.boss ? [392, 523, 659, 784, 1046] : [440, 587, 784]);
        addWave(e.x + e.w / 2, e.y + e.h / 2, e.boss ? 120 : 58, "#facc15");
        addShake(e.boss ? 9 : 3);
        player.exp += e.boss ? 110 : 30;
        player.gold += e.boss ? 150 : 28;
        player.ores += e.boss ? 2 : (Math.random() < 0.5 ? 1 : 0);
        player.kills++;
        if (e.boss && player.chapter < 4) {
          player.chapter++;
          showBanner(`¡Jefe derrotado! Capítulo ${player.chapter} abierto`, 130);
        }
        while (player.exp >= player.nextExp) {
          player.exp -= player.nextExp;
          player.lv++;
          player.nextExp = Math.round(player.nextExp * 1.45);
          player.maxHp += 28; player.hp = player.maxHp;
          player.maxMp += 15; player.mp = player.maxMp;
          player.atk += 5; player.def += 3;
          Sfx.fanfare([523, 659, 784, 1046, 1318]);
          addWave(player.x + player.w / 2, player.y + player.h / 2, 105, "#4ade80");
          addFloat(player.x + 27, player.y - 24, `¡NIVEL ${player.lv}!`, "#4ade80");
        }
        saveProgress();
        return false;
      }
      return true;
    });
  }

  function bindHold(id, key) {
    const el = document.getElementById(id);
    el.addEventListener("touchstart", e => { e.preventDefault(); Sfx.init(); keys[key] = true; });
    el.addEventListener("touchend", e => { e.preventDefault(); keys[key] = false; });
    el.addEventListener("mousedown", () => { Sfx.init(); keys[key] = true; });
    el.addEventListener("mouseup", () => keys[key] = false);
  }
  bindHold("btnUp", "ArrowUp");
  bindHold("btnDown", "ArrowDown");
  bindHold("btnLeft", "ArrowLeft");
  bindHold("btnRight", "ArrowRight");

  document.getElementById("btnAtk").onclick = () => performAttack(1, 74, 0);
  document.getElementById("btnSkill1").onclick = () => performAttack(1.85, 98, 15);
  document.getElementById("btnSkill2").onclick = () => performAttack(2.5, 126, 25);
  document.getElementById("btnFury").onclick = () => {
    if (player.fury < 100 && !veteranMode) {
      addFloat(player.x + 27, player.y - 16, `Furia ${player.fury}%`, "#fbbf24");
      return;
    }
    player.fury = 0;
    performAttack(4.6, 300, 0);
    showBanner(`¡FURIA ELEMENTAL: ${GUARDIANS[player.guardianIdx].name}!`, 95);
  };

  document.getElementById("btnPotion").onclick = () => {
    if (state !== "PLAY") return;
    if (player.potions > 0 || veteranMode) {
      if (!veteranMode) player.potions--;
      player.hp = Math.min(player.maxHp, player.hp + 100);
      player.mp = Math.min(player.maxMp, player.mp + 55);
      Sfx.fanfare([523, 659, 880]);
      addWave(player.x + player.w / 2, player.y + player.h / 2, 56, "#5eead4");
      addFloat(player.x + 27, player.y - 16, "+100 HP / +55 MP", "#5eead4");
    } else if (player.gold >= 30) {
      player.gold -= 30;
      player.potions++;
      addFloat(player.x + 27, player.y - 16, "+1 Poción (-30G)", "#fef08a");
    }
  };

  document.getElementById("btnGuard").onclick = () => {
    if (state !== "PLAY") return;
    player.guardianIdx = (player.guardianIdx + 1) % GUARDIANS.length;
    const g = GUARDIANS[player.guardianIdx];
    Sfx.magicCast(player.guardianIdx);
    addWave(player.x + player.w / 2, player.y + player.h / 2, 52, g.color);
    addFloat(player.x + 27, player.y - 18, `Guardián: ${g.name}`, g.color);
  };

  document.getElementById("btnForge").onclick = () => {
    if (state !== "PLAY") return;
    const cost = (player.weaponLv + 1) * 50;
    if (player.weaponLv < 9 && (veteranMode || (player.gold >= cost && player.ores >= 1))) {
      if (!veteranMode) { player.gold -= cost; player.ores--; }
      player.weaponLv++;
      Sfx.fanfare([587, 784, 988, 1175]);
      addWave(player.x + player.w / 2, player.y + player.h / 2, 64, "#fde047");
      addFloat(player.x + 27, player.y - 20, `¡Arma +${player.weaponLv}!`, "#fde047");
      saveProgress();
    } else {
      addFloat(player.x + 27, player.y - 20, `Forja: ${cost}G + 1 Min`, "#fca5a5");
    }
  };

  const topBar = document.querySelector(".top-bar");
  const btnMute = document.createElement("button");
  btnMute.className = "btn-top";
  btnMute.textContent = "BGM/SFX";
  btnMute.onclick = () => {
    const on = Sfx.toggle();
    btnMute.textContent = on ? "BGM/SFX" : "MUTE";
  };
  topBar.appendChild(btnMute);

  document.getElementById("btnCheat").onclick = () => {
    veteranMode = !veteranMode;
    if (veteranMode) { player.gold = 99999; player.hp = player.maxHp; player.mp = player.maxMp; }
    showBanner(veteranMode ? "Modo Héroe Veterano ACTIVADO" : "Modo Aventura Clásica", 90);
  };

  canvas.addEventListener("click", e => {
    Sfx.init();
    if (state === "SELECT") {
      const cardW = Math.min(230, (canvas.width - 70) / 3);
      const startX = (canvas.width / 2) - (cardW * 1.5 + 14);
      const y = 104, h = 210;
      for (let i = 0; i < 3; i++) {
        const x = startX + i * (cardW + 14);
        if (e.clientX >= x && e.clientX <= x + cardW && e.clientY >= y && e.clientY <= y + h) {
          startGame(i, false);
          return;
        }
      }
      if (e.clientY > y + h + 8) startGame(selectedClass, true);
    } else if (state === "GAMEOVER") {
      state = "SELECT";
    }
  });

  function update() {
    if (bannerTimer > 0) bannerTimer--;
    if (screenShake > 0) screenShake = Math.max(0, screenShake - 0.85);
    if (state !== "PLAY") return;

    if (veteranMode) player.mp = player.maxMp;
    else player.mp = Math.min(player.maxMp, player.mp + 0.06);

    let dx = 0, dy = 0;
    if (keys["ArrowUp"] || keys["w"]) dy -= 1;
    if (keys["ArrowDown"] || keys["s"]) dy += 1;
    if (keys["ArrowLeft"] || keys["a"]) dx -= 1;
    if (keys["ArrowRight"] || keys["d"]) dx += 1;

    if (dx || dy) {
      const len = Math.hypot(dx, dy);
      player.dirX = dx / len;
      player.dirY = dy / len;
      player.x += player.dirX * player.spd;
      player.y += player.dirY * player.spd;
      const prev = Math.floor(player.walkFrame);
      player.walkFrame += 0.22;
      if (Math.floor(player.walkFrame) !== prev && Math.floor(player.walkFrame) % 2 === 0) Sfx.step(player.zoneIdx);
    }

    if (player.x > canvas.width - 44) {
      player.zoneIdx = (player.zoneIdx + 1) % ZONES.length;
      player.x = 42;
      setupZone();
    } else if (player.x < 14) {
      player.zoneIdx = (player.zoneIdx + ZONES.length - 1) % ZONES.length;
      player.x = canvas.width - 78;
      setupZone();
    }
    player.y = Math.max(72, Math.min(canvas.height - 62, player.y));

    if (player.atkTimer > 0) player.atkTimer--;
    if (player.invuln > 0) player.invuln--;

    ambient.forEach(a => {
      a.x += a.vx + Math.sin(Date.now() * 0.002 + a.phase) * 0.25;
      a.y += a.vy;
      if (a.y < 60) a.y = canvas.height - 10;
      if (a.y > canvas.height) a.y = 65;
      if (a.x < 0) a.x = canvas.width;
      if (a.x > canvas.width) a.x = 0;
    });

    enemies.forEach(e => {
      if (e.hitFlash > 0) e.hitFlash--;
      if (e.slowTimer > 0) e.slowTimer--;
      const vx = (player.x + player.w / 2) - (e.x + e.w / 2);
      const vy = (player.y + player.h / 2) - (e.y + e.h / 2);
      const dist = Math.hypot(vx, vy) || 1;

      if (e.boss && dist < 240 && e.cd <= 0) {
        e.telegraph = 30;
        e.cd = 105;
      }
      if (e.cd > 0) e.cd--;
      if (e.telegraph > 0) {
        e.telegraph--;
        if (e.telegraph === 1) {
          // El jefe dispara 3 orbes elementales en abanico
          const baseAng = Math.atan2(vy, vx);
          [-0.28, 0, 0.28].forEach(off => {
            projectiles.push({
              x: e.x + e.w / 2,
              y: e.y + e.h / 2,
              vx: Math.cos(baseAng + off) * 4.4,
              vy: Math.sin(baseAng + off) * 4.4,
              dmg: Math.max(6, e.atk - 3),
              color: player.zoneIdx === 3 ? "#f97316" : "#a855f7",
              life: 95
            });
          });
        }
      }

      const speedMult = (e.telegraph > 0 ? 0.3 : 1) * (e.slowTimer > 0 ? 0.45 : 1);
      if (dist > 30) {
        e.x += (vx / dist) * e.spd * speedMult;
        e.y += (vy / dist) * e.spd * speedMult;
      } else if (player.invuln <= 0 && !veteranMode) {
        const dmg = Math.max(2, e.atk - Math.floor(player.def * 0.55));
        player.hp -= dmg;
        player.invuln = 36;
        Sfx.playerHurt();
        addShake(7);
        addWave(player.x + player.w / 2, player.y + player.h / 2, 48, "#ef4444");
        addFloat(player.x + 27, player.y - 12, `-${dmg}`, "#ef4444");
        if (player.hp <= 0) { player.hp = 0; state = "GAMEOVER"; }
      }
    });

    projectiles.forEach(pr => {
      pr.x += pr.vx;
      pr.y += pr.vy;
      pr.life--;
      if (player.invuln <= 0 && !veteranMode && Math.hypot(pr.x - (player.x + player.w / 2), pr.y - (player.y + player.h / 2)) < 26) {
        pr.life = 0;
        const dmg = Math.max(3, pr.dmg - Math.floor(player.def * 0.45));
        player.hp -= dmg;
        player.invuln = 34;
        Sfx.playerHurt();
        addShake(6);
        addFloat(player.x + 27, player.y - 12, `-${dmg}`, "#fca5a5");
        if (player.hp <= 0) { player.hp = 0; state = "GAMEOVER"; }
      }
    });
    projectiles = projectiles.filter(pr => pr.life > 0);

    floats.forEach(f => { f.y -= 0.85; f.life--; });
    floats = floats.filter(f => f.life > 0);
    particles.forEach(p => { p.x += p.vx; p.y += p.vy; p.vx *= 0.93; p.vy *= 0.93; p.life--; });
    particles = particles.filter(p => p.life > 0);
    shockwaves.forEach(sw => { sw.life--; sw.r += (sw.maxR - sw.r) * 0.25; });
    shockwaves = shockwaves.filter(sw => sw.life > 0);
  }

  function blit(img, x, y, s, flip = false) {
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    ctx.translate(Math.round(x + (flip ? img.width * s : 0)), Math.round(y));
    if (flip) ctx.scale(-1, 1);
    ctx.drawImage(img, 0, 0, img.width * s, img.height * s);
    ctx.restore();
  }

  function shadow(x, y, rx) {
    ctx.fillStyle = "rgba(0,0,0,0.34)";
    ctx.beginPath();
    ctx.ellipse(x, y, rx, rx * 0.3, 0, 0, Math.PI * 2);
    ctx.fill();
  }

  function draw() {
    ctx.save();
    if (screenShake > 0) {
      ctx.translate(Math.round((Math.random() - 0.5) * screenShake * 1.6), Math.round((Math.random() - 0.5) * screenShake * 1.6));
    }
    ctx.clearRect(-20, -20, canvas.width + 40, canvas.height + 40);

    if (state === "SELECT") {
      const grad = ctx.createLinearGradient(0, 0, 0, canvas.height);
      grad.addColorStop(0, "#0f172a");
      grad.addColorStop(1, "#1e1b4b");
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, canvas.width, canvas.height);

      ctx.fillStyle = "#fde047";
      ctx.font = "bold 24px monospace";
      ctx.textAlign = "center";
      ctx.fillText("HEROES LORE: WIND OF SOLTIA", canvas.width / 2, 46);
      ctx.fillStyle = "#cbd5e1";
      ctx.font = "13px monospace";
      ctx.fillText("Edición 16-Bit · Elige tu Guerrero", canvas.width / 2, 72);

      const cardW = Math.min(230, (canvas.width - 70) / 3);
      const startX = (canvas.width / 2) - (cardW * 1.5 + 14);
      CLASSES.forEach((c, i) => {
        const x = startX + i * (cardW + 14);
        const y = 104;
        ctx.fillStyle = "rgba(30, 41, 59, 0.9)";
        ctx.strokeStyle = c.color;
        ctx.lineWidth = 3;
        ctx.fillRect(x, y, cardW, 210);
        ctx.strokeRect(x, y, cardW, 210);

        blit(Art.hero(i, Math.floor(Date.now() / 220) % 4, false), x + cardW / 2 - 48, y + 2, 2);

        ctx.fillStyle = "#fff";
        ctx.font = "bold 13px monospace";
        ctx.fillText(c.name, x + cardW / 2, y + 106);
        ctx.font = "12px monospace";
        ctx.fillStyle = "#94a3b8";
        ctx.fillText(`HP ${c.hp} · MP ${c.mp}`, x + cardW / 2, y + 130);
        ctx.fillText(`ATK ${c.atk} · DEF ${c.def}`, x + cardW / 2, y + 150);
        ctx.fillStyle = "#fde047";
        ctx.fillText("[ COMENZAR ]", x + cardW / 2, y + 186);
      });

      if (localStorage.getItem("soltia_save_v3")) {
        ctx.fillStyle = "#5eead4";
        ctx.font = "bold 13px monospace";
        ctx.fillText("Toca abajo para CONTINUAR partida guardada", canvas.width / 2, canvas.height - 20);
      }
      ctx.restore();
      return;
    }

    const z = ZONES[player.zoneIdx];
    const tick = Math.floor(Date.now() / 170);
    const map = Art.background(player.zoneIdx, canvas.width, canvas.height);
    ctx.drawImage(map, 0, 0, map.width * 3, map.height * 3);

    // Árboles / columnas / rocas
    const tree = Art.tree(player.zoneIdx);
    for (let tx = 18, i = 0; tx < canvas.width - 60; tx += 115, i++) {
      shadow(tx + 48, 158 + (i % 2) * 8, 34);
      blit(tree, tx, 56 + (i % 2) * 8, 2, i % 2 === 1);
      blit(tree, tx + 38, canvas.height - 110 - (i % 3) * 6, 2, i % 2 === 0);
    }

    // Aldea Soltia: Casas + NPCs animados
    if (z.safe) {
      const px = player.x + player.w / 2, py = player.y + player.h / 2;
      getVillageStations().forEach(st => {
        const y = st.cy - 68;
        shadow(st.cx, y + 130, 66);
        blit(Art.house(st.roof, st.icon), st.cx - 72, y, 2);
        blit(Art.npc(st.icon, tick % 2), st.cx + 32, y + 54, 1.8);
        const near = Math.hypot(px - st.cx, py - st.cy) < 96;
        ctx.font = "bold 11px monospace";
        ctx.textAlign = "center";
        ctx.fillStyle = near ? "rgba(250, 204, 21, 0.95)" : "rgba(15, 23, 42, 0.85)";
        ctx.fillRect(st.cx - 42, y + 135, 84, 16);
        ctx.fillStyle = near ? "#111" : "#fef08a";
        ctx.fillText(near ? `[ATK] ${st.label}` : st.label, st.cx, y + 147);
      });
    }

    if (chest) {
      shadow(chest.x + 22, chest.y + 36, 22);
      blit(Art.chest(chest.opened), chest.x - 2, chest.y - 6, 2);
    }

    // Ondas mágicas
    shockwaves.forEach(sw => {
      ctx.save();
      ctx.globalAlpha = Math.max(0, sw.life / sw.maxLife) * 0.78;
      ctx.strokeStyle = sw.color;
      ctx.lineWidth = 3.5;
      ctx.beginPath();
      ctx.arc(sw.x, sw.y, sw.r, 0, Math.PI * 2);
      ctx.stroke();
      ctx.restore();
    });

    // Enemigos y Jefes
    enemies.forEach(e => {
      if (e.telegraph > 0) {
        ctx.fillStyle = "rgba(239, 68, 68, 0.3)";
        ctx.beginPath();
        ctx.arc(e.x + e.w / 2, e.y + e.h / 2, e.w * 1.4, 0, Math.PI * 2);
        ctx.fill();
      }
      const size = e.boss ? 120 : 84;
      shadow(e.x + e.w / 2, e.y + e.h + 4, size * 0.34);
      const faceRight = player.x + player.w / 2 > e.x + e.w / 2;
      blit(Art.enemy(player.zoneIdx, e.boss, tick % 2), e.x + e.w / 2 - size / 2, e.y + e.h - size + 6, size / 48,
        player.zoneIdx === 1 && faceRight);
      if (e.hitFlash > 0) {
        ctx.fillStyle = "rgba(255,255,255,0.55)";
        ctx.fillRect(e.x, e.y, e.w, e.h);
      }
      ctx.fillStyle = "#0f172a";
      ctx.fillRect(e.x, e.y - 10, e.w, 6);
      ctx.fillStyle = e.boss ? "#f97316" : (e.slowTimer > 0 ? "#38bdf8" : "#22c55e");
      ctx.fillRect(e.x, e.y - 10, e.w * Math.max(0, e.hp / e.maxHp), 6);
    });

    // Proyectiles de Jefes
    projectiles.forEach(pr => {
      ctx.save();
      ctx.shadowColor = pr.color;
      ctx.shadowBlur = 12;
      ctx.fillStyle = pr.color;
      ctx.beginPath();
      ctx.arc(pr.x, pr.y, 8, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = "#fff";
      ctx.beginPath();
      ctx.arc(pr.x, pr.y, 3.5, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    });

    // Héroe 48x48 escalado x2
    shadow(player.x + player.w / 2, player.y + player.h + 8, 24);
    if (!(player.invuln > 0 && Math.floor(player.invuln / 4) % 2)) {
      blit(Art.hero(selectedClass, Math.floor(player.walkFrame) % 4, player.atkTimer > 4),
        player.x - 21, player.y - 34, 2, player.dirX < -0.1);
    }

    // Guardián elemental orbitando
    const g = GUARDIANS[player.guardianIdx];
    const ang = Date.now() * 0.0045;
    const gx = player.x + player.w / 2 + Math.cos(ang) * 38;
    const gy = player.y + player.h / 2 + Math.sin(ang) * 38;
    ctx.save();
    ctx.shadowColor = g.color; ctx.shadowBlur = 18; ctx.fillStyle = g.color;
    ctx.beginPath(); ctx.arc(gx, gy, 8, 0, Math.PI * 2); ctx.fill();
    ctx.shadowBlur = 0; ctx.fillStyle = "#fff";
    ctx.fillRect(gx - 3, gy - 3, 3, 3);
    ctx.restore();

    // Estela de corte elemental
    if (player.atkTimer > 0) {
      const cx = player.x + player.w / 2, cy = player.y + player.h / 2;
      const dir = Math.atan2(player.dirY, player.dirX);
      const t = 1 - player.atkTimer / 12, R = player.atkRadius * 0.86;
      ctx.save();
      ctx.globalAlpha = Math.min(1, player.atkTimer / 6);
      ctx.fillStyle = g.color; ctx.shadowColor = g.color; ctx.shadowBlur = 18;
      ctx.beginPath();
      ctx.arc(cx, cy, R, dir - 1.35, dir - 0.5 + t * 1.9);
      ctx.arc(cx, cy, R * 0.64, dir - 0.5 + t * 1.9, dir - 1.35, true);
      ctx.fill();
      ctx.restore();
    }

    // Partículas de combate y ambiente (luciérnagas / brasas / polvo)
    particles.forEach(p => { ctx.fillStyle = p.color; ctx.fillRect(p.x, p.y, 5, 5); });
    ambient.forEach(a => {
      ctx.fillStyle = player.zoneIdx === 3 ? "rgba(251, 146, 60, 0.7)" : "rgba(254, 240, 138, 0.45)";
      ctx.fillRect(a.x, a.y, a.size, a.size);
    });

    // Rayos de luz diagonal en Aldea y Bosque
    if (player.zoneIdx <= 1) {
      ctx.save();
      const rayGrad = ctx.createLinearGradient(0, 60, canvas.width * 0.6, canvas.height);
      rayGrad.addColorStop(0, "rgba(254, 249, 195, 0.11)");
      rayGrad.addColorStop(1, "rgba(254, 249, 195, 0)");
      ctx.fillStyle = rayGrad;
      ctx.beginPath();
      ctx.moveTo(80, 60); ctx.lineTo(260, 60); ctx.lineTo(440, canvas.height); ctx.lineTo(220, canvas.height);
      ctx.fill();
      ctx.restore();
    }

    // Textos flotantes
    ctx.textAlign = "center";
    ctx.font = "bold 13px monospace";
    floats.forEach(f => {
      ctx.lineWidth = 3; ctx.strokeStyle = "#0f172a";
      ctx.strokeText(f.text, f.x, f.y);
      ctx.fillStyle = f.color;
      ctx.fillText(f.text, f.x, f.y);
    });

    if (bannerTimer > 0 && bannerText) {
      ctx.fillStyle = "rgba(15, 23, 42, 0.9)";
      ctx.fillRect(canvas.width / 2 - 215, 68, 430, 28);
      ctx.strokeStyle = "#facc15";
      ctx.lineWidth = 1.5;
      ctx.strokeRect(canvas.width / 2 - 215, 68, 430, 28);
      ctx.fillStyle = "#fef08a";
      ctx.font = "bold 13px monospace";
      ctx.fillText(bannerText, canvas.width / 2, 86);
    }

    // HUD superior
    ctx.fillStyle = "rgba(10, 14, 23, 0.92)";
    ctx.fillRect(0, 0, canvas.width, 56);
    ctx.textAlign = "left";
    ctx.fillStyle = "#fde047";
    ctx.font = "bold 13px monospace";
    ctx.fillText(`Nv.${player.lv} ${CLASSES[selectedClass].name} (+${player.weaponLv}) · ${z.name}`, 12, 18);

    ctx.fillStyle = "#1e293b"; ctx.fillRect(12, 25, 115, 9);
    ctx.fillStyle = "#ef4444"; ctx.fillRect(12, 25, 115 * Math.max(0, player.hp / player.maxHp), 9);

    ctx.fillStyle = "#1e293b"; ctx.fillRect(134, 25, 95, 9);
    ctx.fillStyle = "#38bdf8"; ctx.fillRect(134, 25, 95 * Math.max(0, player.mp / player.maxMp), 9);

    ctx.fillStyle = "#1e293b"; ctx.fillRect(236, 25, 76, 9);
    ctx.fillStyle = "#f97316"; ctx.fillRect(236, 25, 76 * (player.fury / 100), 9);

    ctx.fillStyle = "#e2e8f0";
    ctx.font = "11px monospace";
    ctx.fillText(`Oro:${player.gold}  Min:${player.ores}  Poc:${player.potions}  Guard:${g.name}`, 12, 48);

    if (state === "GAMEOVER") {
      ctx.fillStyle = "rgba(0, 0, 0, 0.82)";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.fillStyle = "#ef4444";
      ctx.font = "bold 28px monospace";
      ctx.textAlign = "center";
      ctx.fillText("HAS CAÍDO EN SOLTIA", canvas.width / 2, canvas.height / 2 - 14);
      ctx.fillStyle = "#fff";
      ctx.font = "14px monospace";
      ctx.fillText("Toca la pantalla para volver a elegir héroe", canvas.width / 2, canvas.height / 2 + 20);
    }
    ctx.restore();
  }

  function loop() { update(); draw(); requestAnimationFrame(loop); }
  loop();
})();
JS

# 4. Asegurar que index.html cargue audio.js y art.js antes de game.js
cat << 'HTML' > www/index.html
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>Heroes Lore: Wind of Soltia</title>
  <link rel="stylesheet" href="style.css" />
</head>
<body>
  <canvas id="gameCanvas"></canvas>

  <div class="top-bar">
    <button id="btnPotion" class="btn-top">Poción</button>
    <button id="btnGuard" class="btn-top">Guardián</button>
    <button id="btnForge" class="btn-top">Forjar</button>
    <button id="btnCheat" class="btn-top">Veterano</button>
  </div>

  <div class="controls">
    <div class="dpad">
      <div></div><button id="btnUp" class="pad">▲</button><div></div>
      <button id="btnLeft" class="pad">◀</button><div></div><button id="btnRight" class="pad">▶</button>
      <div></div><button id="btnDown" class="pad">▼</button><div></div>
    </div>
    <div class="actions">
      <button id="btnSkill1" class="act skill">HAB 1</button>
      <button id="btnSkill2" class="act skill">HAB 2</button>
      <button id="btnFury" class="act fury">FURIA</button>
      <button id="btnAtk" class="act main">ATK</button>
    </div>
  </div>

  <script src="audio.js"></script>
  <script src="art.js"></script>
  <script src="game.js"></script>
</body>
</html>
HTML

npx cap sync android
git add www/index.html www/audio.js www/art.js www/game.js
git commit -m "Full 16-bit overhaul: 48x48 shaded sprites, NPCs, multi-channel BGM, boss projectiles & elemental VFX"
git push origin main

sleep 6
RUN_ID=$(gh run list --limit 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN_ID" --exit-status

rm -rf "$HOME/soltia_artifacts"
mkdir -p "$HOME/soltia_artifacts"
gh run download "$RUN_ID" -D "$HOME/soltia_artifacts"

cp "$HOME/soltia_artifacts/WindOfSoltia-APK/app-debug.apk" "$OUT_DIR/WindOfSoltia-v1.0.apk"
cp "$HOME/soltia_artifacts/WindOfSoltia-J2ME/WindOfSoltia-v1.0.jar" "$OUT_DIR/WindOfSoltia-v1.0.jar"
cp "$HOME/soltia_artifacts/WindOfSoltia-J2ME/WindOfSoltia-v1.0.jad" "$OUT_DIR/WindOfSoltia-v1.0.jad"

ls -lh /sdcard/Download/WindOfSoltia-v1.0.*
