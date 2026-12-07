#!/data/data/com.termux/files/usr/bin/bash
set -e

PROJECT_DIR="$HOME/wind-of-soltia-apk"
OUT_DIR="/sdcard/Download"
mkdir -p "$OUT_DIR" "$PROJECT_DIR/www"
cd "$PROJECT_DIR"

cat << 'JS' > www/game.js
(() => {
  const canvas = document.getElementById("gameCanvas");
  const ctx = canvas.getContext("2d");
  ctx.imageSmoothingEnabled = false;

  function resize() {
    canvas.width = window.innerWidth;
    canvas.height = window.innerHeight;
    ctx.imageSmoothingEnabled = false;
  }
  window.addEventListener("resize", resize);
  resize();

  // ===== AUDIO CHIPTUNE & RPG SFX =====
  let audioCtx = null;
  let soundEnabled = true;

  function ensureAudio() {
    if (!soundEnabled) return null;
    try {
      if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
      if (audioCtx.state === "suspended") audioCtx.resume();
      return audioCtx;
    } catch (_) {
      return null;
    }
  }

  function playSfx(freqStart, freqEnd = null, dur = 0.09, type = "square", vol = 0.055, delay = 0) {
    const a = ensureAudio();
    if (!a) return;
    try {
      const t0 = a.currentTime + delay;
      const osc = a.createOscillator();
      const gain = a.createGain();
      osc.type = type;
      osc.frequency.setValueAtTime(Math.max(40, freqStart), t0);
      if (freqEnd !== null) {
        osc.frequency.exponentialRampToValueAtTime(Math.max(40, freqEnd), t0 + dur);
      }
      gain.gain.setValueAtTime(0.0001, t0);
      gain.gain.linearRampToValueAtTime(vol, t0 + 0.008);
      gain.gain.exponentialRampToValueAtTime(0.0008, t0 + dur);
      osc.connect(gain);
      gain.connect(a.destination);
      osc.start(t0);
      osc.stop(t0 + dur + 0.01);
    } catch (_) {}
  }

  function playArpeggio(notes, stepDur = 0.065, type = "triangle", vol = 0.06) {
    notes.forEach((n, idx) => {
      playSfx(n, n * 1.03, stepDur * 1.15, type, vol, idx * stepDur);
    });
  }

  const CLASSES = [
    { name: "Caballero Espada", hp: 170, mp: 65, atk: 26, def: 15, spd: 3.1, armor: "#4da6ff", cape: "#c62828", weapon: "#eceff1" },
    { name: "Lancero del Viento", hp: 145, mp: 80, atk: 29, def: 11, spd: 3.7, armor: "#43a047", cape: "#fbc02d", weapon: "#e0f7fa" },
    { name: "Espadachín Místico", hp: 130, mp: 115, atk: 24, def: 10, spd: 3.4, armor: "#8e24aa", cape: "#29b6f6", weapon: "#ea80fc" }
  ];

  const GUARDIANS = [
    { name: "Ignis (Fuego)", color: "#ff5722", bonusAtk: 8, skill: "Llamarada" },
    { name: "Undine (Agua)", color: "#29b6f6", bonusAtk: 6, skill: "Oleada Gélida" },
    { name: "Sylph (Viento)", color: "#66bb6a", bonusAtk: 7, skill: "Ciclón Cortante" },
    { name: "Gnome (Tierra)", color: "#d4a359", bonusAtk: 8, skill: "Sismo Rúnico" }
  ];

  const ZONES = [
    { name: "Aldea Soltia", ground: "#3b6e3c", path: "#b89664", border: "#244725", safe: true, quest: "Habla con el Anciano o visita la Forja" },
    { name: "Bosque de los Susurros", ground: "#224a2b", path: "#6e5536", border: "#122917", safe: false, quest: "Derrota a las Bestias del Bosque" },
    { name: "Ruinas Antiguas", ground: "#4a443d", path: "#8c8275", border: "#2b2723", safe: false, quest: "Limpia las Ruinas y el Guardián" },
    { name: "Caverna Volcánica", ground: "#47201a", path: "#7d3528", border: "#260f0c", safe: false, quest: "Vence al Señor Ígneo de Soltia" }
  ];

  // ===== ARTE PIXEL DETALLADO =====
  const cache = {};
  function mk(w, h) { const c = document.createElement("canvas"); c.width = w; c.height = h; return c; }
  function painter(g) {
    return {
      r(x, y, w, h, c) { g.fillStyle = c; g.fillRect(x, y, w, h); },
      e(cx, cy, rx, ry, c) {
        g.fillStyle = c;
        for (let y = -ry; y <= ry; y++) {
          const w = Math.round(rx * Math.sqrt(Math.max(0, 1 - (y * y) / ((ry + 0.5) * (ry + 0.5)))));
          g.fillRect(cx - w, cy + y, w * 2, 1);
        }
      }
    };
  }
  function outline(c, color = "#140f1c") {
    const g = c.getContext("2d"), { width: w, height: h } = c;
    const src = g.getImageData(0, 0, w, h).data;
    const solid = (x, y) => x >= 0 && y >= 0 && x < w && y < h && src[(y * w + x) * 4 + 3] > 0;
    g.fillStyle = color;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++)
      if (!solid(x, y) && (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1))) g.fillRect(x, y, 1, 1);
  }
  function shade(hex, f) {
    const n = parseInt(hex.slice(1), 16);
    const ch = s => Math.max(0, Math.min(255, Math.round(((n >> s) & 255) * f)));
    return `rgb(${ch(16)},${ch(8)},${ch(0)})`;
  }
  function sprite(key, w, h, paint) {
    if (!cache[key]) {
      const c = mk(w, h);
      paint(painter(c.getContext("2d")));
      outline(c);
      cache[key] = c;
    }
    return cache[key];
  }

  function heroSprite(cls, frame) {
    const c = CLASSES[cls];
    return sprite(`h_v2_${cls}_${frame}`, 32, 32, p => {
      const A = c.armor, Ad = shade(A, 0.62), Al = shade(A, 1.38), C = c.cape, Cd = shade(C, 0.62), Cl = shade(C, 1.25);
      const step = [0, 2, 0, -2][frame], bob = frame % 2;

      p.r(7, 13 + bob, 9, 12, Cd);
      p.r(8, 13 + bob, 7, 10, C);
      p.r(8, 13 + bob, 7, 1, Cl);
      p.r(5, 19 + bob, 5, 8, C);
      p.r(5, 25 + bob, 4, 2, Cd);
      p.r(9, 16 + bob, 2, 9, Cd);

      p.r(12 + step, 23, 3, 5, "#3e3148");
      p.r(13 + step, 23, 1, 5, "#5c4a6b");
      p.r(17 - step, 23, 3, 5, "#4d3d5c");
      p.r(18 - step, 23, 1, 5, "#6f5982");
      p.r(11 + step, 27, 5, 3, "#5e361e");
      p.r(11 + step, 27, 5, 1, "#8a5430");
      p.r(17 - step, 27, 5, 3, "#6e4024");
      p.r(17 - step, 27, 5, 1, "#a3653b");

      p.r(11, 14 + bob, 10, 10, A);
      p.r(11, 14 + bob, 3, 10, Ad);
      p.r(14, 15 + bob, 4, 5, Al);
      p.r(11, 21 + bob, 10, 2, "#4e2f15");
      p.r(12, 21 + bob, 8, 1, "#7a4921");
      p.r(15, 21 + bob, 2, 2, "#ffd54f");
      p.r(15, 21 + bob, 1, 1, "#fff9c4");

      p.r(9, 14 + bob, 4, 4, Al);
      p.r(9, 17 + bob, 4, 1, Ad);
      p.r(19, 14 + bob, 4, 4, Al);
      p.r(19, 17 + bob, 4, 1, Ad);

      p.r(11, 6 + bob, 11, 9, "#f7c79e");
      p.r(11, 13 + bob, 11, 2, "#d4926c");
      p.r(18, 9 + bob, 2, 3, "#241533");
      p.r(18, 9 + bob, 1, 1, "#ffffff");
      p.r(19, 11 + bob, 1, 1, "#f48fb1");

      const H = ["#f2c14e", "#8d4a2f", "#d9d4f2"][cls];
      p.r(10, 3 + bob, 12, 4, H);
      p.r(9, 5 + bob, 5, 8, H);
      p.r(13, 2 + bob, 6, 1, shade(H, 1.25));
      p.r(19, 6 + bob, 3, 2, shade(H, 1.15));
      p.r(9, 10 + bob, 2, 4, shade(H, 0.68));
      if (cls === 0) {
        p.r(10, 6 + bob, 12, 2, "#c62828");
        p.r(11, 6 + bob, 10, 1, "#ef5350");
        p.r(7, 7 + bob, 3, 3, "#b71c1c");
      } else if (cls === 1) {
        p.r(11, 2 + bob, 3, 3, "#ffd54f");
        p.r(12, 5 + bob, 8, 1, "#fbc02d");
      } else {
        p.r(15, 3 + bob, 2, 2, "#40c4ff");
        p.r(15, 3 + bob, 1, 1, "#ffffff");
      }

      if (cls === 0) {
        p.r(24, 3 + bob, 3, 16, c.weapon);
        p.r(24, 4 + bob, 1, 14, "#ffffff");
        p.r(26, 5 + bob, 1, 14, "#78909c");
        p.r(25, 2 + bob, 1, 1, "#ffffff");
        p.r(22, 19 + bob, 7, 2, "#ffca28");
        p.r(24, 21 + bob, 3, 3, "#5d361d");
      } else if (cls === 1) {
        p.r(25, 6 + bob, 2, 23, "#9c6b39");
        p.r(25, 6 + bob, 1, 23, "#c48d52");
        p.r(24, 2 + bob, 4, 5, c.weapon);
        p.r(24, 2 + bob, 1, 5, "#ffffff");
        p.r(25, 0 + bob, 2, 2, "#ffffff");
        p.r(23, 7 + bob, 6, 2, "#fbc02d");
        p.r(22, 9 + bob, 3, 3, "#e53935");
      } else {
        p.r(24, 4 + bob, 3, 15, c.weapon);
        p.r(25, 2 + bob, 1, 17, "#ffffff");
        p.r(24, 6 + bob, 1, 10, "#f3e5f5");
        p.r(22, 19 + bob, 7, 2, "#29b6f6");
        p.r(24, 21 + bob, 3, 3, "#3e225c");
      }
      p.r(21, 19 + bob, 4, 3, "#f7c79e");
    });
  }

  function enemySprite(zone, boss, frame) {
    return sprite(`e_v2_${zone}_${boss}_${frame}`, 32, 32, p => {
      const f = frame % 2;
      if (zone === 1) {
        const B = boss ? "#6a4c93" : "#7b6a5c", D = shade(B, 0.62), L = shade(B, 1.38);
        p.e(18, 19 + f, 10, 6, B);
        p.e(18, 17 + f, 8, 2, L);
        p.e(19, 22 + f, 7, 2, L);
        [[10, 0], [14, 1], [21, 0], [25, 1]].forEach(([x, k]) => p.r(x, 23, 3, 6 - ((k + f) % 2), k ? B : D));
        p.r(27, 12 + f, 3, 7, D);
        p.r(28, 9 + f, 3, 4, L);
        p.e(9, 14 + f, 6, 5, B);
        p.r(1, 15 + f, 6, 4, L);
        p.r(1, 15 + f, 2, 2, "#222");
        p.r(7, 6 + f, 3, 5, D);
        p.r(12, 6 + f, 3, 5, L);
        p.r(7, 12 + f, 2, 2, "#ff5252");
        p.r(7, 12 + f, 1, 1, "#ffffff");
        p.r(3, 19 + f, 1, 2, "#ffffff");
        p.r(6, 19 + f, 1, 2, "#ffffff");
        for (let x = 13; x < 25; x += 3) p.r(x, 12 + f, 2, 2, D);
      } else if (zone === 2) {
        const B = "#e8e0c8", D = "#a89f87", L = "#faf6e8";
        p.e(16, 9 + f, 7, 6, B);
        p.e(15, 6 + f, 5, 2, L);
        p.r(12, 14 + f, 8, 3, B);
        p.r(12, 8 + f, 3, 3, "#1b1226");
        p.r(18, 8 + f, 3, 3, "#1b1226");
        p.r(13, 9 + f, 1, 1, "#4dfcff");
        p.r(19, 9 + f, 1, 1, "#4dfcff");
        p.r(14, 15 + f, 1, 2, D);
        p.r(17, 15 + f, 1, 2, D);
        p.r(15, 17 + f, 2, 8, D);
        [18, 20, 22].forEach(y => p.r(11, y + f, 10, 1, L));
        p.r(8, 18 + f, 2, 7, B);
        p.r(22, 18 + f, 2, 7, B);
        p.r(12, 24, 2, 6, B);
        p.r(18, 24, 2, 6, B);
        p.r(10, 29, 4, 2, D);
        p.r(18, 29, 4, 2, D);
        p.r(25, 10 + f, 2, 17, "#8d6e63");
        p.r(23, 8 + f, 6, 5, "#b0bec5");
        p.r(24, 8 + f, 4, 1, "#ffffff");
        if (boss) {
          p.r(9, 2 + f, 14, 3, "#ffca28");
          p.r(10, 2 + f, 12, 1, "#fff59d");
          [9, 15, 21].forEach(x => p.r(x, f, 2, 2, "#ffca28"));
          p.r(8, 17 + f, 16, 3, "#7b1fa2");
        }
      } else {
        const B = boss ? "#8e1f1f" : "#d84315", D = shade(B, 0.62), L = "#ffb300";
        p.r(2, 9 + f * 2, 8, 9, D);
        p.r(3, 10 + f * 2, 5, 5, B);
        p.r(22, 9 + f * 2, 8, 9, D);
        p.r(24, 10 + f * 2, 5, 5, B);
        p.r(2, 17 + f * 2, 3, 4, D);
        p.r(27, 17 + f * 2, 3, 4, D);
        p.e(16, 20 + f, 7, 7, B);
        p.e(16, 11 + f, 6, 5, B);
        p.e(15, 8 + f, 4, 2, shade(B, 1.3));
        p.e(16, 21 + f, 3, 4, L);
        p.e(16, 22 + f, 1, 2, "#fff59d");
        p.r(8, 3 + f, 3, 6, "#f5deb3");
        p.r(21, 3 + f, 3, 6, "#f5deb3");
        p.r(10, 7 + f, 2, 2, "#f5deb3");
        p.r(20, 7 + f, 2, 2, "#f5deb3");
        p.r(12, 10 + f, 3, 2, "#ffee58");
        p.r(18, 10 + f, 3, 2, "#ffee58");
        p.r(12, 10 + f, 1, 1, "#ffffff");
        p.r(18, 10 + f, 1, 1, "#ffffff");
        p.r(13, 14 + f, 7, 1, "#2b0b0b");
        p.r(11, 26, 3, 5, D);
        p.r(19, 26, 3, 5, D);
      }
    });
  }

  function treeSprite(zone) {
    return sprite(`t_v2_${zone}`, 40, 48, p => {
      if (zone === 3) {
        p.e(20, 36, 15, 10, "#3a2a2a");
        p.e(17, 31, 9, 8, "#52393a");
        p.e(16, 28, 6, 3, "#6d4c4c");
        p.r(14, 26, 5, 2, "#8d6663");
        p.r(22, 33, 2, 8, "#ff7043");
        p.r(24, 39, 5, 2, "#ffb300");
        p.r(22, 34, 1, 5, "#ffe082");
        return;
      }
      if (zone === 2) {
        p.r(13, 12, 14, 30, "#9e978a");
        p.r(13, 12, 4, 30, "#716b61");
        p.r(23, 12, 2, 30, "#c4bdae");
        p.r(10, 40, 20, 6, "#8a8377");
        p.r(10, 40, 20, 1, "#b5ae9f");
        p.r(11, 9, 11, 4, "#b5ae9f");
        p.r(19, 22, 2, 9, "#4f4a43");
        p.r(13, 36, 7, 4, "#5d7a45");
        return;
      }
      p.r(17, 30, 7, 15, "#6d4c41");
      p.r(17, 30, 3, 15, "#4e342e");
      p.r(22, 31, 1, 13, "#8d6e63");
      p.r(13, 43, 15, 3, "#4e342e");
      p.e(20, 22, 17, 12, "#1f5c33");
      p.e(18, 17, 13, 10, "#2e7d42");
      p.e(17, 11, 9, 7, "#43a052");
      [[12, 8], [19, 6], [9, 17], [24, 15], [15, 22], [28, 22]].forEach(([x, y]) => p.r(x, y, 3, 2, "#8be06c"));
    });
  }

  function houseSprite(roof, icon) {
    return sprite("house_v2_" + icon, 56, 52, p => {
      p.r(40, 6, 6, 14, "#8d8078");
      p.r(39, 5, 8, 3, "#b8aba2");
      p.r(7, 24, 42, 24, "#ecd9b2");
      p.r(7, 24, 42, 4, "#b89f76");
      p.r(7, 24, 3, 24, "#6d4c41");
      p.r(46, 24, 3, 24, "#6d4c41");
      for (let i = 0; i < 20; i++) {
        const col = i % 4 === 3 ? shade(roof, 0.62) : (i % 4 === 0 ? shade(roof, 1.2) : roof);
        p.r(24 - i, 5 + i, 8 + i * 2, 1, col);
      }
      p.r(2, 25, 52, 2, shade(roof, 0.48));
      p.r(23, 33, 10, 15, "#6d4126");
      p.r(25, 35, 2, 13, "#9c6139");
      p.r(30, 41, 2, 2, "#ffd54f");
      [12, 37].forEach(x => {
        p.r(x, 31, 8, 8, "#ffe082");
        p.r(x + 1, 32, 2, 2, "#fffde7");
        p.r(x + 3, 31, 1, 8, "#6d4c41");
        p.r(x, 34, 8, 1, "#6d4c41");
      });
      p.r(23, 16, 10, 8, "#5d4037");
      if (icon === 0) { p.r(25, 18, 6, 2, "#eceff1"); p.r(27, 20, 2, 3, "#bcaaa4"); }
      else if (icon === 1) { p.r(27, 17, 2, 2, "#ffffff"); p.r(25, 19, 6, 4, "#ef5350"); }
      else { p.r(27, 17, 2, 4, "#ffee58"); p.r(27, 22, 2, 1, "#ffee58"); }
      p.r(4, 48, 48, 2, "#8c8275");
    });
  }

  function chestSprite(open) {
    return sprite("chest_v2_" + open, 20, 18, p => {
      p.r(2, 8, 16, 8, "#8d5524");
      p.r(3, 9, 14, 2, "#a86a30");
      p.r(2, 8, 16, 1, "#5d3a1a");
      if (open) { p.r(2, 2, 16, 4, "#6d4126"); p.r(3, 7, 14, 2, "#2b1b12"); }
      else { p.r(2, 4, 16, 4, "#a86a30"); p.r(4, 3, 12, 1, "#d9944c"); }
      p.r(5, open ? 9 : 3, 2, open ? 7 : 13, "#ffca28");
      p.r(13, open ? 9 : 3, 2, open ? 7 : 13, "#ffca28");
      if (!open) { p.r(9, 8, 3, 4, "#ffee58"); p.r(9, 8, 1, 1, "#ffffff"); }
    });
  }

  let bg = null, bgKey = "";
  function background(zi) {
    const key = `${zi}_${canvas.width}_${canvas.height}`;
    if (key === bgKey) return bg;
    const S = 3, w = Math.ceil(canvas.width / S), h = Math.ceil(canvas.height / S);
    bg = mk(w, h); bgKey = key;
    const p = painter(bg.getContext("2d"));
    let seed = 71 + zi * 977;
    const rnd = n => { seed = (seed * 16807) % 2147483647; return seed % n; };
    const pal = [
      ["#4c8c46", "#437d3f", "#5da250", "#c9a56b", "#b38f58"],
      ["#2c5c38", "#265032", "#397046", "#80633f", "#6e5435"],
      ["#6a6458", "#5d584e", "#7a7466", "#9d9484", "#878072"],
      ["#4a2620", "#3d1f1b", "#5c3028", "#7d4a3a", "#693c30"]
    ][zi];
    p.r(0, 0, w, h, pal[0]);
    for (let i = 0; i < w * h / 20; i++) p.r(rnd(w), rnd(h), 1 + rnd(3), 1, pal[1 + rnd(2)]);
    const mid = Math.round(h * 0.52) + 6;
    for (let x = 0; x < w; x++) {
      const o = Math.round(Math.sin(x / 17) * 2);
      p.r(x, mid + o - 7, 1, 15, pal[4]);
      p.r(x, mid + o - 5, 1, 11, pal[3]);
      if (x % 6 === 0) p.r(x, mid + o - 4, 1, 1, shade("#d8be92", 1.1));
    }
    for (let i = 0; i < w / 3; i++) p.r(rnd(w), mid - 4 + rnd(9), 2, 1, pal[4]);
    for (let i = 0; i < w * h / 650; i++) {
      const x = rnd(w), y = rnd(h);
      if (Math.abs(y - mid) < 10) continue;
      if (zi < 2) {
        p.r(x, y, 1, 3, pal[2]); p.r(x + 2, y + 1, 1, 2, pal[2]);
        if (i % 4 === 0) { const f = ["#fff59d", "#f48fb1", "#fff"][rnd(3)]; p.r(x - 1, y - 1, 3, 1, f); p.r(x, y - 2, 1, 3, f); }
      } else if (zi === 2) { p.r(x, y, 6, 4, pal[4]); p.r(x, y, 6, 1, pal[3]); p.r(x, y + 4, 6, 1, pal[1]); }
      else if (i % 3 === 0) { p.e(x, y, 5 + rnd(4), 2, "#bf360c"); p.e(x, y, 3, 1, "#ffb300"); }
      else p.r(x, y, 5, 1, "#2a1210");
    }
    return bg;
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
    ctx.fillStyle = "rgba(0,0,0,0.3)";
    ctx.beginPath(); ctx.ellipse(x, y, rx, rx * 0.3, 0, 0, Math.PI * 2); ctx.fill();
  }

  let state = "SELECT";
  let selectedClass = 0;
  let veteranMode = false;

  const player = {
    x: 240, y: 210, w: 48, h: 48,
    dirX: 1, dirY: 0, walkFrame: 0,
    lv: 1, exp: 0, nextExp: 50,
    hp: 170, maxHp: 170, mp: 65, maxMp: 65,
    atk: 26, def: 15, spd: 3.1, weaponLv: 0,
    gold: 180, potions: 3, ores: 2,
    fury: 0, guardianIdx: 0, zoneIdx: 0,
    chapter: 1, kills: 0, atkTimer: 0, atkRadius: 68, invuln: 0,
    armor: "#4da6ff", cape: "#c62828", weapon: "#eceff1", className: "Caballero Espada"
  };

  let enemies = [];
  let chest = null;
  let floats = [];
  let particles = [];
  let shockwaves = [];
  let screenShake = 0;
  let bannerText = "";
  let bannerTimer = 0;
  const keys = {};

  function addShake(amount) {
    screenShake = Math.max(screenShake, amount);
  }

  function addShockwave(x, y, maxR, color) {
    shockwaves.push({ x, y, r: 8, maxR, color, life: 16, maxLife: 16 });
  }

  function showBanner(text, frames = 110) {
    bannerText = text;
    bannerTimer = frames;
  }

  function addFloat(x, y, text, color = "#fff") {
    floats.push({ x, y, text, color, life: 50 });
  }

  function saveProgress() {
    try {
      localStorage.setItem("soltia_save_v2", JSON.stringify({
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
      const raw = localStorage.getItem("soltia_save_v2");
      if (!raw) return false;
      const d = JSON.parse(raw);
      selectedClass = CLASSES[d.selectedClass] ? d.selectedClass : 0;
      const c = CLASSES[selectedClass];
      Object.assign(player, c, {
        className: c.name,
        lv: d.lv || 1, exp: d.exp || 0, nextExp: d.nextExp || 50,
        hp: d.hp || c.hp, maxHp: d.maxHp || c.hp,
        mp: d.mp || c.mp, maxMp: d.maxMp || c.mp,
        atk: d.atk || c.atk, def: d.def || c.def,
        weaponLv: d.weaponLv || 0, gold: d.gold ?? 180,
        potions: d.potions ?? 3, ores: d.ores ?? 2,
        fury: d.fury || 0, guardianIdx: d.guardianIdx || 0,
        zoneIdx: d.zoneIdx || 0, chapter: d.chapter || 1, kills: d.kills || 0
      });
      return true;
    } catch (_) { return false; }
  }

  function setupZone() {
    enemies = [];
    chest = null;
    const z = ZONES[player.zoneIdx];
    showBanner(`Cap.${player.chapter} — ${z.name}`, 100);
    playArpeggio(z.safe ? [440, 554, 659] : [330, 392, 494], 0.06, "triangle", 0.045);
    if (z.safe) return;

    chest = {
      x: canvas.width * 0.72,
      y: canvas.height * 0.28,
      opened: false
    };

    const count = 3 + player.zoneIdx * 2;
    for (let i = 0; i < count; i++) {
      const isBoss = i === count - 1;
      const maxHp = (55 + player.zoneIdx * 38) * (isBoss ? 2.8 : 1);
      enemies.push({
        x: canvas.width * 0.45 + Math.random() * (canvas.width * 0.38),
        y: 95 + Math.random() * (canvas.height - 180),
        w: isBoss ? 64 : 44,
        h: isBoss ? 64 : 44,
        hp: maxHp,
        maxHp,
        atk: 11 + player.zoneIdx * 6 + (isBoss ? 8 : 0),
        spd: isBoss ? 1.5 : 1.75 + Math.random() * 0.5,
        boss: isBoss,
        hitFlash: 0,
        telegraph: 0,
        cd: 40 + Math.floor(Math.random() * 40)
      });
    }
  }

  function startGame(idx, useSave = false) {
    const c = CLASSES[idx];
    selectedClass = idx;
    if (useSave && loadProgress()) {
      player.x = 120;
      player.y = canvas.height * 0.52;
      state = "PLAY";
      setupZone();
      playArpeggio([523, 659, 784, 1046], 0.065, "square", 0.05);
      return;
    }
    Object.assign(player, c, {
      className: c.name,
      x: 120, y: canvas.height * 0.52,
      lv: 1, exp: 0, nextExp: 50,
      hp: c.hp, maxHp: c.hp, mp: c.mp, maxMp: c.mp,
      atk: c.atk, def: c.def, spd: c.spd, weaponLv: 0,
      gold: 180, potions: 3, ores: 2,
      fury: 0, guardianIdx: 0, zoneIdx: 0,
      chapter: 1, kills: 0, atkTimer: 0, invuln: 0
    });
    state = "PLAY";
    setupZone();
    playArpeggio([440, 554, 659, 880], 0.065, "square", 0.05);
  }

  function getVillageStations() {
    return [
      { cx: canvas.width * 0.28, cy: canvas.height * 0.34 + 6, roof: "#b8342c", label: "FORJA", icon: 0 },
      { cx: canvas.width * 0.52, cy: canvas.height * 0.34 + 6, roof: "#2767b0", label: "POSADA", icon: 1 },
      { cx: canvas.width * 0.75, cy: canvas.height * 0.34 + 6, roof: "#3d8b40", label: "ANCIANO", icon: 2 }
    ];
  }

  function interactVillageOrChest() {
    if (state !== "PLAY") return false;
    const z = ZONES[player.zoneIdx];
    const px = player.x + player.w / 2;
    const py = player.y + player.h / 2;

    if (z.safe) {
      const st = getVillageStations();
      if (Math.hypot(px - st[0].cx, py - st[0].cy) < 92) {
        const cost = (player.weaponLv + 1) * 50;
        if (player.weaponLv < 9 && (veteranMode || (player.gold >= cost && player.ores >= 1))) {
          if (!veteranMode) { player.gold -= cost; player.ores--; }
          player.weaponLv++;
          playArpeggio([587, 784, 988, 1175], 0.06, "square", 0.055);
          addShockwave(st[0].cx, st[0].cy, 64, "#ffd54f");
          addFloat(player.x + 24, player.y - 16, `Herrero: ¡Arma +${player.weaponLv}!`, "#ffd54f");
          saveProgress();
        } else {
          playSfx(210, 150, 0.12, "sawtooth", 0.04);
          addFloat(player.x + 24, player.y - 16, `Forja pide ${cost}G + 1 Mineral`, "#ffab91");
        }
        return true;
      }
      if (Math.hypot(px - st[1].cx, py - st[1].cy) < 92) {
        player.hp = player.maxHp;
        player.mp = player.maxMp;
        if (player.gold >= 30) {
          player.gold -= 30;
          player.potions++;
          addFloat(player.x + 24, player.y - 16, "HP/MP llenos + 1 Poción (-30G)", "#80cbc4");
        } else {
          addFloat(player.x + 24, player.y - 16, "Descanso en posada: HP/MP llenos", "#80cbc4");
        }
        playArpeggio([523, 659, 784], 0.07, "sine", 0.07);
        addShockwave(px, py, 56, "#80cbc4");
        saveProgress();
        return true;
      }
      if (Math.hypot(px - st[2].cx, py - st[2].cy) < 92) {
        playArpeggio([494, 659, 740], 0.07, "triangle", 0.055);
        showBanner("Anciano: Cruza al este hacia el Bosque y derrota al Jefe", 130);
        addFloat(player.x + 24, player.y - 16, "¡Bendición del Viento!", "#fff59d");
        return true;
      }
    }

    if (chest && !chest.opened && Math.hypot(px - (chest.x + 18), py - (chest.y + 18)) < 75) {
      chest.opened = true;
      const bonusGold = 60 + player.zoneIdx * 35;
      player.gold += bonusGold;
      player.ores += 1;
      player.potions += 1;
      playArpeggio([587, 740, 880, 1175], 0.06, "triangle", 0.065);
      addShockwave(chest.x + 16, chest.y + 12, 58, "#ffd54f");
      addFloat(chest.x + 16, chest.y - 12, `¡Cofre! +${bonusGold}G +1 Min +1 Poc`, "#ffd54f");
      saveProgress();
      return true;
    }
    return false;
  }

  function performAttack(mult = 1, radius = 68, mpCost = 0) {
    if (state !== "PLAY") return;
    if (interactVillageOrChest() && mult === 1) return;

    if (mpCost > 0 && !veteranMode) {
      if (player.mp < mpCost) {
        playSfx(180, 120, 0.1, "sawtooth", 0.04);
        addFloat(player.x + 24, player.y - 14, "Sin MP", "#ff8a80");
        return;
      }
      player.mp -= mpCost;
    }

    player.atkTimer = 11;
    player.atkRadius = radius;
    const g = GUARDIANS[player.guardianIdx];
    const dmgBase = (player.atk + g.bonusAtk + player.weaponLv * 7) * mult * (veteranMode ? 5 : 1);

    if (mult >= 4) {
      playArpeggio([330, 440, 659, 880, 1175], 0.055, "sawtooth", 0.065);
      addShockwave(player.x + player.w / 2, player.y + player.h / 2, 165, g.color);
      addShake(9);
    } else if (mult > 1) {
      playSfx(620, 240, 0.14, "sawtooth", 0.06);
      addShockwave(player.x + player.w / 2, player.y + player.h / 2, radius * 0.85, g.color);
      addShake(5);
    } else {
      playSfx(420, 160, 0.085, "square", 0.05);
      addShake(2);
    }

    const pCount = mult >= 4 ? 26 : (mult > 1 ? 18 : 12);
    for (let i = 0; i < pCount; i++) {
      const ang = Math.random() * Math.PI * 2;
      const spd = (mult >= 4 ? 4.5 : 2.5) + Math.random() * 4.5;
      particles.push({
        x: player.x + player.w / 2,
        y: player.y + player.h / 2,
        vx: Math.cos(ang) * spd,
        vy: Math.sin(ang) * spd,
        color: i % 3 === 0 ? "#ffffff" : g.color,
        life: 16 + Math.floor(Math.random() * 10)
      });
    }

    let hitAny = false;
    enemies.forEach(e => {
      const dx = (e.x + e.w / 2) - (player.x + player.w / 2);
      const dy = (e.y + e.h / 2) - (player.y + player.h / 2);
      if (Math.hypot(dx, dy) <= radius + e.w / 2) {
        hitAny = true;
        const dmg = Math.max(1, Math.round(dmgBase + Math.random() * 7));
        e.hp -= dmg;
        e.hitFlash = 7;
        e.telegraph = 0;
        player.fury = Math.min(100, player.fury + 15);
        addShockwave(e.x + e.w / 2, e.y + e.h / 2, e.boss ? 56 : 36, g.color);
        addFloat(e.x + e.w / 2, e.y - 10, `-${dmg}`, g.color);
      }
    });

    if (hitAny) {
      playSfx(190, 85, 0.07, "square", 0.05);
    }

    enemies = enemies.filter(e => {
      if (e.hp <= 0) {
        playArpeggio(e.boss ? [392, 523, 659, 784, 1046] : [440, 587, 784], 0.06, "triangle", 0.065);
        addShockwave(e.x + e.w / 2, e.y + e.h / 2, e.boss ? 110 : 54, "#ffd54f");
        addShake(e.boss ? 8 : 3);
        player.exp += e.boss ? 100 : 28;
        player.gold += e.boss ? 140 : 25;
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
          player.maxHp += 26; player.hp = player.maxHp;
          player.maxMp += 14; player.mp = player.maxMp;
          player.atk += 5; player.def += 3;
          playArpeggio([523, 659, 784, 1046, 1318], 0.075, "square", 0.06);
          addShockwave(player.x + player.w / 2, player.y + player.h / 2, 95, "#81c784");
          addFloat(player.x + 24, player.y - 24, `¡NIVEL ${player.lv}!`, "#81c784");
        }
        saveProgress();
        return false;
      }
      return true;
    });
  }

  function bindHold(id, key) {
    const el = document.getElementById(id);
    el.addEventListener("touchstart", e => { e.preventDefault(); ensureAudio(); keys[key] = true; });
    el.addEventListener("touchend", e => { e.preventDefault(); keys[key] = false; });
    el.addEventListener("mousedown", () => { ensureAudio(); keys[key] = true; });
    el.addEventListener("mouseup", () => keys[key] = false);
  }
  bindHold("btnUp", "ArrowUp");
  bindHold("btnDown", "ArrowDown");
  bindHold("btnLeft", "ArrowLeft");
  bindHold("btnRight", "ArrowRight");

  document.getElementById("btnAtk").onclick = () => performAttack(1, 68, 0);
  document.getElementById("btnSkill1").onclick = () => performAttack(1.8, 92, 15);
  document.getElementById("btnSkill2").onclick = () => performAttack(2.4, 118, 25);
  document.getElementById("btnFury").onclick = () => {
    if (player.fury < 100 && !veteranMode) {
      playSfx(240, 180, 0.08, "triangle", 0.04);
      addFloat(player.x + 24, player.y - 16, `Furia ${player.fury}%`, "#ffb74d");
      return;
    }
    player.fury = 0;
    performAttack(4.5, 280, 0);
    showBanner(`¡FURIA ELEMENTAL: ${GUARDIANS[player.guardianIdx].name}!`, 95);
  };

  document.getElementById("btnPotion").onclick = () => {
    if (state !== "PLAY") return;
    if (player.potions > 0 || veteranMode) {
      if (!veteranMode) player.potions--;
      player.hp = Math.min(player.maxHp, player.hp + 95);
      player.mp = Math.min(player.maxMp, player.mp + 50);
      playArpeggio([523, 659, 880], 0.06, "sine", 0.07);
      addShockwave(player.x + player.w / 2, player.y + player.h / 2, 52, "#80cbc4");
      addFloat(player.x + 24, player.y - 16, "+95 HP / +50 MP", "#80cbc4");
    } else if (player.gold >= 30) {
      player.gold -= 30;
      player.potions++;
      playSfx(660, 880, 0.08, "triangle", 0.05);
      addFloat(player.x + 24, player.y - 16, "+1 Poción (-30G)", "#fff59d");
    }
  };

  document.getElementById("btnGuard").onclick = () => {
    if (state !== "PLAY") return;
    player.guardianIdx = (player.guardianIdx + 1) % GUARDIANS.length;
    const g = GUARDIANS[player.guardianIdx];
    playArpeggio([494, 659, 880], 0.055, "triangle", 0.055);
    addShockwave(player.x + player.w / 2, player.y + player.h / 2, 48, g.color);
    addFloat(player.x + 24, player.y - 18, `Guardián: ${g.name}`, g.color);
  };

  document.getElementById("btnForge").onclick = () => {
    if (state !== "PLAY") return;
    const cost = (player.weaponLv + 1) * 50;
    if (player.weaponLv < 9 && (veteranMode || (player.gold >= cost && player.ores >= 1))) {
      if (!veteranMode) { player.gold -= cost; player.ores--; }
      player.weaponLv++;
      playArpeggio([587, 784, 988, 1175], 0.06, "square", 0.055);
      addShockwave(player.x + player.w / 2, player.y + player.h / 2, 60, "#ffd54f");
      addFloat(player.x + 24, player.y - 20, `¡Arma +${player.weaponLv}!`, "#ffd54f");
      saveProgress();
    } else {
      playSfx(210, 150, 0.1, "sawtooth", 0.04);
      addFloat(player.x + 24, player.y - 20, `Forja: ${cost}G + 1 Min`, "#ffab91");
    }
  };

  // Botón de sonido en la barra superior
  const topBar = document.querySelector(".top-bar");
  const btnMute = document.createElement("button");
  btnMute.className = "btn-top";
  btnMute.id = "btnMute";
  btnMute.textContent = "SFX ON";
  btnMute.onclick = () => {
    soundEnabled = !soundEnabled;
    btnMute.textContent = soundEnabled ? "SFX ON" : "SFX OFF";
    if (soundEnabled) playSfx(660, 880, 0.08, "triangle", 0.05);
  };
  topBar.appendChild(btnMute);

  document.getElementById("btnCheat").onclick = () => {
    veteranMode = !veteranMode;
    if (veteranMode) {
      player.gold = 99999;
      player.hp = player.maxHp;
      player.mp = player.maxMp;
    }
    playArpeggio(veteranMode ? [440, 659, 880] : [659, 440], 0.07, "square", 0.05);
    showBanner(veteranMode ? "Modo Héroe Veterano ACTIVADO" : "Modo Aventura Clásica", 90);
  };

  window.addEventListener("keydown", e => {
    keys[e.key] = true;
    if (state === "SELECT") {
      if (e.key === "ArrowRight") { selectedClass = (selectedClass + 1) % 3; playSfx(520, 640, 0.05, "square", 0.04); }
      if (e.key === "ArrowLeft") { selectedClass = (selectedClass + 2) % 3; playSfx(520, 640, 0.05, "square", 0.04); }
      if (e.key === "Enter" || e.key === " ") startGame(selectedClass, false);
    } else if (state === "PLAY") {
      if (e.key === " " || e.key === "j") performAttack(1, 68, 0);
      if (e.key === "k") performAttack(1.8, 92, 15);
    } else if (state === "GAMEOVER" && (e.key === "Enter" || e.key === " ")) {
      state = "SELECT";
    }
  });
  window.addEventListener("keyup", e => { keys[e.key] = false; });

  canvas.addEventListener("click", e => {
    ensureAudio();
    if (state === "SELECT") {
      const cardW = Math.min(230, (canvas.width - 70) / 3);
      const startX = (canvas.width / 2) - (cardW * 1.5 + 14);
      const y = 112;
      const h = 195;
      for (let i = 0; i < 3; i++) {
        const x = startX + i * (cardW + 14);
        if (e.clientX >= x && e.clientX <= x + cardW && e.clientY >= y && e.clientY <= y + h) {
          startGame(i, false);
          return;
        }
      }
      if (e.clientY > y + h + 10) {
        startGame(selectedClass, true);
      }
    } else if (state === "GAMEOVER") {
      state = "SELECT";
    }
  });

  function update() {
    if (bannerTimer > 0) bannerTimer--;
    if (screenShake > 0) screenShake = Math.max(0, screenShake - 0.8);
    if (state !== "PLAY") return;

    if (veteranMode) player.mp = player.maxMp;
    else player.mp = Math.min(player.maxMp, player.mp + 0.05);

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
      const prevStep = Math.floor(player.walkFrame);
      player.walkFrame += 0.22;
      if (Math.floor(player.walkFrame) !== prevStep && Math.floor(player.walkFrame) % 2 === 0) {
        playSfx(135, 95, 0.035, "triangle", 0.02);
      }
    }

    if (player.x > canvas.width - 42) {
      player.zoneIdx = (player.zoneIdx + 1) % ZONES.length;
      player.x = 42;
      setupZone();
    } else if (player.x < 14) {
      player.zoneIdx = (player.zoneIdx + ZONES.length - 1) % ZONES.length;
      player.x = canvas.width - 76;
      setupZone();
    }
    player.y = Math.max(72, Math.min(canvas.height - 56, player.y));

    if (player.atkTimer > 0) player.atkTimer--;
    if (player.invuln > 0) player.invuln--;

    enemies.forEach(e => {
      if (e.hitFlash > 0) e.hitFlash--;
      const vx = (player.x + player.w / 2) - (e.x + e.w / 2);
      const vy = (player.y + player.h / 2) - (e.y + e.h / 2);
      const dist = Math.hypot(vx, vy) || 1;

      if (e.boss && dist < 135 && e.cd <= 0) {
        e.telegraph = 28;
        e.cd = 95;
        playSfx(190, 290, 0.16, "sawtooth", 0.045);
      }
      if (e.cd > 0) e.cd--;
      if (e.telegraph > 0) e.telegraph--;

      const speedMult = e.telegraph > 0 ? 0.35 : 1;
      if (dist > 28) {
        e.x += (vx / dist) * e.spd * speedMult;
        e.y += (vy / dist) * e.spd * speedMult;
      } else if (player.invuln <= 0 && !veteranMode) {
        const dmg = Math.max(2, e.atk - Math.floor(player.def * 0.55));
        player.hp -= dmg;
        player.invuln = 36;
        playSfx(165, 65, 0.16, "sawtooth", 0.07);
        addShake(7);
        addShockwave(player.x + player.w / 2, player.y + player.h / 2, 46, "#ef5350");
        addFloat(player.x + 24, player.y - 12, `-${dmg}`, "#ef5350");
        if (player.hp <= 0) {
          player.hp = 0;
          state = "GAMEOVER";
          playArpeggio([330, 262, 196, 131], 0.11, "sawtooth", 0.06);
        }
      }
    });

    floats.forEach(f => { f.y -= 0.8; f.life--; });
    floats = floats.filter(f => f.life > 0);
    particles.forEach(p => { p.x += p.vx; p.y += p.vy; p.vx *= 0.94; p.vy *= 0.94; p.life--; });
    particles = particles.filter(p => p.life > 0);
    shockwaves.forEach(sw => {
      sw.life--;
      sw.r += (sw.maxR - sw.r) * 0.25;
    });
    shockwaves = shockwaves.filter(sw => sw.life > 0);
  }

  function drawVillageStructures() {
    const px = player.x + player.w / 2;
    const py = player.y + player.h / 2;
    getVillageStations().forEach(st => {
      const y = st.cy - 52;
      shadow(st.cx, y + 99, 54);
      blit(houseSprite(st.roof, st.icon), st.cx - 56, y, 2);
      const near = Math.hypot(px - st.cx, py - st.cy) < 92;
      ctx.font = "bold 11px monospace";
      ctx.textAlign = "center";
      ctx.fillStyle = near ? "rgba(255, 213, 79, 0.92)" : "rgba(15, 20, 32, 0.84)";
      ctx.fillRect(st.cx - 38, y + 104, 76, 15);
      ctx.fillStyle = near ? "#111" : "#ffe082";
      ctx.fillText(near ? `[ATK] ${st.label}` : st.label, st.cx, y + 115);
    });
  }

  function draw() {
    ctx.save();
    if (screenShake > 0) {
      const sx = (Math.random() - 0.5) * screenShake * 1.6;
      const sy = (Math.random() - 0.5) * screenShake * 1.6;
      ctx.translate(Math.round(sx), Math.round(sy));
    }
    ctx.clearRect(-20, -20, canvas.width + 40, canvas.height + 40);

    if (state === "SELECT") {
      ctx.fillStyle = "#101522";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.fillStyle = "#ffd54f";
      ctx.font = "bold 24px monospace";
      ctx.textAlign = "center";
      ctx.fillText("HEROES LORE: WIND OF SOLTIA", canvas.width / 2, 48);
      ctx.fillStyle = "#cfd8dc";
      ctx.font = "13px monospace";
      ctx.fillText("Elige tu Guerrero para comenzar en Aldea Soltia", canvas.width / 2, 76);

      const cardW = Math.min(230, (canvas.width - 70) / 3);
      const startX = (canvas.width / 2) - (cardW * 1.5 + 14);
      CLASSES.forEach((c, i) => {
        const x = startX + i * (cardW + 14);
        const y = 112;
        ctx.fillStyle = "#1b2438";
        ctx.strokeStyle = c.armor;
        ctx.lineWidth = 3;
        ctx.fillRect(x, y, cardW, 195);
        ctx.strokeRect(x, y, cardW, 195);

        blit(heroSprite(i, Math.floor(Date.now() / 220) % 4), x + cardW / 2 - 32, y + 2, 2);

        ctx.fillStyle = "#fff";
        ctx.font = "bold 13px monospace";
        ctx.fillText(c.name, x + cardW / 2, y + 76);
        ctx.font = "12px monospace";
        ctx.fillStyle = "#b0bec5";
        ctx.fillText(`HP ${c.hp} · MP ${c.mp}`, x + cardW / 2, y + 102);
        ctx.fillText(`ATK ${c.atk} · DEF ${c.def}`, x + cardW / 2, y + 124);
        ctx.fillStyle = "#ffd54f";
        ctx.fillText("[ ELEGIR HÉROE ]", x + cardW / 2, y + 166);
      });

      if (localStorage.getItem("soltia_save_v2")) {
        ctx.fillStyle = "#80cbc4";
        ctx.font = "bold 13px monospace";
        ctx.fillText("Toca abajo para CONTINUAR partida guardada", canvas.width / 2, canvas.height - 22);
      }
      ctx.restore();
      return;
    }

    const z = ZONES[player.zoneIdx];
    const tick = Math.floor(Date.now() / 160);
    ctx.imageSmoothingEnabled = false;
    const map = background(player.zoneIdx);
    ctx.drawImage(map, 0, 0, map.width * 3, map.height * 3);

    const tree = treeSprite(player.zoneIdx);
    for (let tx = 20, i = 0; tx < canvas.width - 60; tx += 110, i++) {
      shadow(tx + 40, 146 + (i % 2) * 8, 30);
      blit(tree, tx, 56 + (i % 2) * 8, 2, i % 2 === 1);
      blit(tree, tx + 35, canvas.height - 96 - (i % 3) * 6, 2, i % 2 === 0);
    }

    if (z.safe) drawVillageStructures();

    if (chest) {
      shadow(chest.x + 16, chest.y + 28, 20);
      blit(chestSprite(chest.opened), chest.x - 4, chest.y - 6, 2);
    }

    ctx.fillStyle = "rgba(255, 213, 79, 0.35)";
    ctx.fillRect(0, 62, 12, canvas.height - 62);
    ctx.fillRect(canvas.width - 12, 62, 12, canvas.height - 62);

    // Ondas expansivas (VFX)
    shockwaves.forEach(sw => {
      ctx.save();
      ctx.globalAlpha = Math.max(0, sw.life / sw.maxLife) * 0.75;
      ctx.strokeStyle = sw.color;
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.arc(sw.x, sw.y, sw.r, 0, Math.PI * 2);
      ctx.stroke();
      ctx.restore();
    });

    enemies.forEach(e => {
      if (e.telegraph > 0) {
        ctx.fillStyle = "rgba(255, 82, 82, 0.28)";
        ctx.beginPath();
        ctx.arc(e.x + e.w / 2, e.y + e.h / 2, e.w * 1.45, 0, Math.PI * 2);
        ctx.fill();
      }
      const size = e.boss ? 96 : 64;
      shadow(e.x + e.w / 2, e.y + e.h + 2, size * 0.34);
      const faceRight = player.x + player.w / 2 > e.x + e.w / 2;
      blit(enemySprite(player.zoneIdx, e.boss, tick % 2), e.x + e.w / 2 - size / 2, e.y + e.h - size + 4, size / 32,
        player.zoneIdx === 1 && faceRight);
      if (e.hitFlash > 0) {
        ctx.fillStyle = "rgba(255, 255, 255, 0.55)";
        ctx.fillRect(e.x, e.y, e.w, e.h);
      }
      ctx.fillStyle = "#111";
      ctx.fillRect(e.x, e.y - 9, e.w, 6);
      ctx.fillStyle = e.boss ? "#ff7043" : "#66bb6a";
      ctx.fillRect(e.x, e.y - 9, e.w * Math.max(0, e.hp / e.maxHp), 6);
    });

    shadow(player.x + player.w / 2, player.y + player.h + 6, 20);
    if (!(player.invuln > 0 && Math.floor(player.invuln / 4) % 2)) {
      blit(heroSprite(selectedClass, Math.floor(player.walkFrame) % 4), player.x - 8, player.y - 8, 2, player.dirX < -0.1);
    }

    const g = GUARDIANS[player.guardianIdx];
    const ang = Date.now() * 0.0045;
    const gx = player.x + player.w / 2 + Math.cos(ang) * 34;
    const gy = player.y + player.h / 2 + Math.sin(ang) * 34;
    ctx.save();
    ctx.shadowColor = g.color; ctx.shadowBlur = 16; ctx.fillStyle = g.color;
    ctx.beginPath(); ctx.arc(gx, gy, 7, 0, Math.PI * 2); ctx.fill();
    ctx.shadowBlur = 0; ctx.fillStyle = "#fff";
    ctx.fillRect(gx - 3, gy - 3, 3, 3);
    ctx.restore();

    if (player.atkTimer > 0) {
      const cx = player.x + player.w / 2, cy = player.y + player.h / 2;
      const dir = Math.atan2(player.dirY, player.dirX);
      const t = 1 - player.atkTimer / 11, R = player.atkRadius * 0.82;
      ctx.save();
      ctx.globalAlpha = Math.min(1, player.atkTimer / 6);
      ctx.fillStyle = g.color; ctx.shadowColor = g.color; ctx.shadowBlur = 16;
      ctx.beginPath();
      ctx.arc(cx, cy, R, dir - 1.3, dir - 0.5 + t * 1.8);
      ctx.arc(cx, cy, R * 0.66, dir - 0.5 + t * 1.8, dir - 1.3, true);
      ctx.fill();
      ctx.restore();
    }

    particles.forEach(p => {
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x, p.y, 5, 5);
    });

    ctx.textAlign = "center";
    ctx.font = "bold 13px monospace";
    floats.forEach(f => {
      ctx.lineWidth = 3;
      ctx.strokeStyle = "#111";
      ctx.strokeText(f.text, f.x, f.y);
      ctx.fillStyle = f.color;
      ctx.fillText(f.text, f.x, f.y);
    });

    if (bannerTimer > 0 && bannerText) {
      ctx.fillStyle = "rgba(15, 20, 32, 0.88)";
      ctx.fillRect(canvas.width / 2 - 210, 68, 420, 28);
      ctx.strokeStyle = "#ffd54f";
      ctx.lineWidth = 1.5;
      ctx.strokeRect(canvas.width / 2 - 210, 68, 420, 28);
      ctx.fillStyle = "#ffe082";
      ctx.font = "bold 13px monospace";
      ctx.fillText(bannerText, canvas.width / 2, 86);
    }

    ctx.fillStyle = "rgba(10, 14, 22, 0.9)";
    ctx.fillRect(0, 0, canvas.width, 56);
    ctx.textAlign = "left";
    ctx.fillStyle = "#ffd54f";
    ctx.font = "bold 13px monospace";
    ctx.fillText(`Nv.${player.lv} ${player.className} (+${player.weaponLv}) · ${z.name}`, 12, 18);

    ctx.fillStyle = "#263238";
    ctx.fillRect(12, 25, 115, 9);
    ctx.fillStyle = "#ef5350";
    ctx.fillRect(12, 25, 115 * Math.max(0, player.hp / player.maxHp), 9);

    ctx.fillStyle = "#263238";
    ctx.fillRect(134, 25, 95, 9);
    ctx.fillStyle = "#42a5f5";
    ctx.fillRect(134, 25, 95 * Math.max(0, player.mp / player.maxMp), 9);

    ctx.fillStyle = "#263238";
    ctx.fillRect(236, 25, 76, 9);
    ctx.fillStyle = "#ffa726";
    ctx.fillRect(236, 25, 76 * (player.fury / 100), 9);

    ctx.fillStyle = "#eceff1";
    ctx.font = "11px monospace";
    ctx.fillText(`Oro:${player.gold}  Min:${player.ores}  Poc:${player.potions}  Guard:${g.name}`, 12, 48);

    if (state === "GAMEOVER") {
      ctx.fillStyle = "rgba(0, 0, 0, 0.78)";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.fillStyle = "#ef5350";
      ctx.font = "bold 28px monospace";
      ctx.textAlign = "center";
      ctx.fillText("HAS CAÍDO EN SOLTIA", canvas.width / 2, canvas.height / 2 - 14);
      ctx.fillStyle = "#fff";
      ctx.font = "14px monospace";
      ctx.fillText("Toca la pantalla para volver a elegir héroe", canvas.width / 2, canvas.height / 2 + 20);
    }
    ctx.restore();
  }

  function loop() {
    update();
    draw();
    requestAnimationFrame(loop);
  }
  loop();
})();
JS

npx cap sync android
git add www/game.js
git commit -m "Add expressive chiptune SFX, mute toggle, hit flash, shockwaves and screen shake"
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
