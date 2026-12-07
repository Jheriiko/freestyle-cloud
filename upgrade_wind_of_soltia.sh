#!/data/data/com.termux/files/usr/bin/bash
set -e

PROJECT_DIR="$HOME/wind-of-soltia-apk"
OUT_DIR="/sdcard/Download"
mkdir -p "$OUT_DIR" "$PROJECT_DIR/www" "$PROJECT_DIR/j2me-soltia/src"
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

  let audioCtx = null;
  function playSfx(freq, dur = 0.08, type = "square", vol = 0.05) {
    try {
      if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
      const osc = audioCtx.createOscillator();
      const gain = audioCtx.createGain();
      osc.type = type;
      osc.frequency.setValueAtTime(freq, audioCtx.currentTime);
      gain.gain.setValueAtTime(vol, audioCtx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + dur);
      osc.connect(gain);
      gain.connect(audioCtx.destination);
      osc.start();
      osc.stop(audioCtx.currentTime + dur);
    } catch (_) {}
  }

  // Matrices de sprites pixelados 16x16:
  // '.' transparente, 'H' casco/cabello, 'S' piel, 'A' armadura, 'C' capa/acento, 'W' arma, 'O' contorno oscuro
  const HERO_SPRITE = [
    ".....OOOOOO.....",
    "....OHHHHHHO....",
    "...OHHWWWWWHHO..",
    "...OSSSSSSSSO...",
    "....OSSSSSSO....",
    ".....OOOOOO.....",
    "...OOAAAAAAOO...",
    "..OCWAAAAAAWCO..",
    "..OCW.AAAA.WCO..",
    "..OCW.AAAA.WCO..",
    "...OO.AAAA.OO...",
    ".....OOOOOO.....",
    "....OAA..AAO....",
    "....OAA..AAO....",
    "...OOOO..OOOO...",
    "................"
  ];

  const ENEMY_SPRITE = [
    "....OOOOOOOO....",
    "...ORRRRRRRRO...",
    "..ORROOOOOORRO..",
    "..ORRRO..ORRRO..",
    "...ORRRRRRRRO...",
    "....OOOOOOOO....",
    "..OOOVVVVVVOOO..",
    ".OOVVVVVVVVVVOO.",
    ".OOVV.VVVV.VVOO.",
    "..OO..VVVV..OO..",
    ".....OV..VO.....",
    "....OOV..VOO....",
    "....OO....OO....",
    "...OO......OO...",
    "................",
    "................"
  ];

  const BOSS_SPRITE = [
    "..OO..OOOO..OO..",
    ".OORROOOOOORROO.",
    ".OORRRRRRRRRROO.",
    "..ORROOOOOORRO..",
    "...OORRRRRRROO..",
    "....OOOOOOOO....",
    ".OOOOVVVVVVVVOOO",
    "OOVVVVWWWWWWVVVO",
    "OOVVVVW.VV.WVVVO",
    ".OOOVVVVVVVVVOOO",
    "..OOVVV..VVVOO..",
    "..OOVV....VVOO..",
    ".OOOVV....VVVOOO",
    ".OOOO......OOOO.",
    "................",
    "................"
  ];

  const TREE_SPRITE = [
    "....OOOOOOOO....",
    "..OOGGGGGGGGOO..",
    ".OGGGGGGGGGGGGO.",
    "OGGGGGGGGGGGGGGO",
    "OGGGGGGGGGGGGGGO",
    ".OGGGGGGGGGGGGO.",
    "..OOOGGGGGGOOO..",
    "....OOOOOOOO....",
    "......OBBBO.....",
    "......OBBBO.....",
    "......OBBBO.....",
    "......OBBBO.....",
    ".....OBBBBBO....",
    "....OOOOOOOO....",
    "................",
    "................"
  ];

  function drawPixelMatrix(matrix, x, y, scale, palette) {
    for (let r = 0; r < matrix.length; r++) {
      const row = matrix[r];
      for (let c = 0; c < row.length; c++) {
        const ch = row[c];
        if (ch === "." || !palette[ch]) continue;
        ctx.fillStyle = palette[ch];
        ctx.fillRect(Math.floor(x + c * scale), Math.floor(y + r * scale), Math.ceil(scale), Math.ceil(scale));
      }
    }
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
  let bannerText = "";
  let bannerTimer = 0;
  const keys = {};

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
      const c = CLASSES[d.selectedClass || 0] || CLASSES[0];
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
      playSfx(659, 0.14);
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
    playSfx(523, 0.12);
  }

  function interactVillageOrChest() {
    if (state !== "PLAY") return false;
    const z = ZONES[player.zoneIdx];
    const px = player.x + player.w / 2;
    const py = player.y + player.h / 2;

    if (z.safe) {
      // Puesto de Forja (izquierda-arriba)
      if (Math.hypot(px - (canvas.width * 0.28), py - (canvas.height * 0.34)) < 95) {
        const cost = (player.weaponLv + 1) * 50;
        if (player.weaponLv < 9 && (veteranMode || (player.gold >= cost && player.ores >= 1))) {
          if (!veteranMode) { player.gold -= cost; player.ores--; }
          player.weaponLv++;
          playSfx(880, 0.15);
          addFloat(player.x, player.y - 16, `Herrero: ¡Arma +${player.weaponLv}!`, "#ffd54f");
          saveProgress();
        } else {
          addFloat(player.x, player.y - 16, `Forja pide ${cost}G + 1 Mineral`, "#ffab91");
        }
        return true;
      }
      // Puesto de Pociones / Descanso (centro-arriba)
      if (Math.hypot(px - (canvas.width * 0.52), py - (canvas.height * 0.34)) < 95) {
        player.hp = player.maxHp;
        player.mp = player.maxMp;
        if (player.gold >= 30) {
          player.gold -= 30;
          player.potions++;
          addFloat(player.x, player.y - 16, "HP/MP llenos + 1 Poción (-30G)", "#80cbc4");
        } else {
          addFloat(player.x, player.y - 16, "Descanso en posada: HP/MP llenos", "#80cbc4");
        }
        playSfx(659, 0.12);
        saveProgress();
        return true;
      }
      // Anciano de Soltia (derecha-arriba)
      if (Math.hypot(px - (canvas.width * 0.75), py - (canvas.height * 0.34)) < 95) {
        showBanner("Anciano: Cruza al este hacia el Bosque y derrota al Jefe", 130);
        addFloat(player.x, player.y - 16, "¡Bendición del Viento!", "#fff59d");
        return true;
      }
    }

    if (chest && !chest.opened && Math.hypot(px - (chest.x + 18), py - (chest.y + 18)) < 75) {
      chest.opened = true;
      const bonusGold = 60 + player.zoneIdx * 35;
      player.gold += bonusGold;
      player.ores += 1;
      player.potions += 1;
      playSfx(784, 0.14);
      addFloat(chest.x, chest.y - 12, `¡Cofre! +${bonusGold}G +1 Min +1 Poc`, "#ffd54f");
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
        addFloat(player.x, player.y - 14, "Sin MP", "#ff8a80");
        return;
      }
      player.mp -= mpCost;
    }

    player.atkTimer = 11;
    player.atkRadius = radius;
    const g = GUARDIANS[player.guardianIdx];
    const dmgBase = (player.atk + g.bonusAtk + player.weaponLv * 7) * mult * (veteranMode ? 5 : 1);
    playSfx(mult > 2 ? 740 : (mult > 1 ? 587 : 330), 0.1, "square", 0.06);

    for (let i = 0; i < 12; i++) {
      particles.push({
        x: player.x + player.w / 2,
        y: player.y + player.h / 2,
        vx: (Math.random() - 0.5) * 7,
        vy: (Math.random() - 0.5) * 7,
        color: g.color,
        life: 18
      });
    }

    enemies.forEach(e => {
      const dx = (e.x + e.w / 2) - (player.x + player.w / 2);
      const dy = (e.y + e.h / 2) - (player.y + player.h / 2);
      if (Math.hypot(dx, dy) <= radius + e.w / 2) {
        const dmg = Math.max(1, Math.round(dmgBase + Math.random() * 7));
        e.hp -= dmg;
        e.telegraph = 0;
        player.fury = Math.min(100, player.fury + 15);
        addFloat(e.x + e.w / 2, e.y - 10, `-${dmg}`, g.color);
      }
    });

    enemies = enemies.filter(e => {
      if (e.hp <= 0) {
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
          playSfx(880, 0.18, "triangle", 0.07);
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
    el.addEventListener("touchstart", e => { e.preventDefault(); keys[key] = true; });
    el.addEventListener("touchend", e => { e.preventDefault(); keys[key] = false; });
    el.addEventListener("mousedown", () => keys[key] = true);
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
      playSfx(587, 0.12);
      addFloat(player.x + 24, player.y - 16, "+95 HP / +50 MP", "#80cbc4");
    } else if (player.gold >= 30) {
      player.gold -= 30;
      player.potions++;
      addFloat(player.x + 24, player.y - 16, "+1 Poción (-30G)", "#fff59d");
    }
  };

  document.getElementById("btnGuard").onclick = () => {
    if (state !== "PLAY") return;
    player.guardianIdx = (player.guardianIdx + 1) % GUARDIANS.length;
    const g = GUARDIANS[player.guardianIdx];
    playSfx(698, 0.1);
    addFloat(player.x + 24, player.y - 18, `Guardián: ${g.name}`, g.color);
  };

  document.getElementById("btnForge").onclick = () => {
    if (state !== "PLAY") return;
    const cost = (player.weaponLv + 1) * 50;
    if (player.weaponLv < 9 && (veteranMode || (player.gold >= cost && player.ores >= 1))) {
      if (!veteranMode) { player.gold -= cost; player.ores--; }
      player.weaponLv++;
      playSfx(880, 0.15);
      addFloat(player.x + 24, player.y - 20, `¡Arma +${player.weaponLv}!`, "#ffd54f");
      saveProgress();
    } else {
      addFloat(player.x + 24, player.y - 20, `Forja: ${cost}G + 1 Min`, "#ffab91");
    }
  };

  document.getElementById("btnCheat").onclick = () => {
    veteranMode = !veteranMode;
    if (veteranMode) {
      player.gold = 99999;
      player.hp = player.maxHp;
      player.mp = player.maxMp;
    }
    showBanner(veteranMode ? "Modo Héroe Veterano ACTIVADO" : "Modo Aventura Clásica", 90);
  };

  window.addEventListener("keydown", e => {
    keys[e.key] = true;
    if (state === "SELECT") {
      if (e.key === "ArrowRight") selectedClass = (selectedClass + 1) % 3;
      if (e.key === "ArrowLeft") selectedClass = (selectedClass + 2) % 3;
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
      player.walkFrame += 0.2;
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
      const vx = (player.x + player.w / 2) - (e.x + e.w / 2);
      const vy = (player.y + player.h / 2) - (e.y + e.h / 2);
      const dist = Math.hypot(vx, vy) || 1;

      if (e.boss && dist < 135 && e.cd <= 0) {
        e.telegraph = 28;
        e.cd = 95;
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
        playSfx(145, 0.14, "sawtooth", 0.06);
        addFloat(player.x + 24, player.y - 12, `-${dmg}`, "#ef5350");
        if (player.hp <= 0) {
          player.hp = 0;
          state = "GAMEOVER";
        }
      }
    });

    floats.forEach(f => { f.y -= 0.8; f.life--; });
    floats = floats.filter(f => f.life > 0);
    particles.forEach(p => { p.x += p.vx; p.y += p.vy; p.life--; });
    particles = particles.filter(p => p.life > 0);
  }

  function drawVillageStructures() {
    const stations = [
      { x: canvas.width * 0.28 - 32, y: canvas.height * 0.34 - 28, roof: "#b71c1c", wall: "#d7ccc8", label: "FORJA" },
      { x: canvas.width * 0.52 - 32, y: canvas.height * 0.34 - 28, roof: "#1565c0", wall: "#eceff1", label: "POSADA" },
      { x: canvas.width * 0.75 - 32, y: canvas.height * 0.34 - 28, roof: "#2e7d32", wall: "#ffe0b2", label: "ANCIANO" }
    ];
    stations.forEach(s => {
      ctx.fillStyle = s.wall;
      ctx.fillRect(s.x, s.y + 18, 64, 34);
      ctx.strokeStyle = "#212121";
      ctx.lineWidth = 2;
      ctx.strokeRect(s.x, s.y + 18, 64, 34);

      ctx.fillStyle = s.roof;
      ctx.beginPath();
      ctx.moveTo(s.x - 6, s.y + 18);
      ctx.lineTo(s.x + 32, s.y - 2);
      ctx.lineTo(s.x + 70, s.y + 18);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();

      ctx.fillStyle = "#fff";
      ctx.font = "bold 11px monospace";
      ctx.textAlign = "center";
      ctx.fillText(s.label, s.x + 32, s.y - 6);
    });
  }

  function draw() {
    ctx.clearRect(0, 0, canvas.width, canvas.height);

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

        drawPixelMatrix(HERO_SPRITE, x + cardW / 2 - 24, y + 14, 3, {
          O: "#111", H: "#ffe082", S: "#ffcc99", A: c.armor, C: c.cape, W: c.weapon
        });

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
      return;
    }

    const z = ZONES[player.zoneIdx];
    ctx.fillStyle = z.ground;
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    // Sendero principal horizontal
    ctx.fillStyle = z.path;
    ctx.fillRect(0, canvas.height * 0.52 - 18, canvas.width, 36);

    // Árboles pixelados perimetrales
    for (let tx = 36; tx < canvas.width - 40; tx += 110) {
      drawPixelMatrix(TREE_SPRITE, tx, 64, 2.5, {
        O: "#0d1b10", G: z.border, B: "#5d4037"
      });
      drawPixelMatrix(TREE_SPRITE, tx + 35, canvas.height - 108, 2.5, {
        O: "#0d1b10", G: z.border, B: "#5d4037"
      });
    }

    if (z.safe) {
      drawVillageStructures();
    }

    if (chest) {
      ctx.fillStyle = chest.opened ? "#6d4c41" : "#ffb300";
      ctx.fillRect(chest.x, chest.y, 32, 24);
      ctx.strokeStyle = "#212121";
      ctx.lineWidth = 2;
      ctx.strokeRect(chest.x, chest.y, 32, 24);
    }

    // Portales izquierdo / derecho
    ctx.fillStyle = "rgba(255, 213, 79, 0.35)";
    ctx.fillRect(0, 62, 12, canvas.height - 62);
    ctx.fillRect(canvas.width - 12, 62, 12, canvas.height - 62);

    // Enemigos
    enemies.forEach(e => {
      if (e.telegraph > 0) {
        ctx.fillStyle = "rgba(255, 82, 82, 0.24)";
        ctx.beginPath();
        ctx.arc(e.x + e.w / 2, e.y + e.h / 2, e.w * 1.4, 0, Math.PI * 2);
        ctx.fill();
      }
      const sc = e.boss ? 4 : 2.75;
      drawPixelMatrix(e.boss ? BOSS_SPRITE : ENEMY_SPRITE, e.x, e.y, sc, {
        O: "#111", R: e.boss ? "#ffab00" : "#e53935", V: e.boss ? "#6a1b9a" : "#4e342e", W: "#fff59d"
      });
      ctx.fillStyle = "#111";
      ctx.fillRect(e.x, e.y - 9, e.w, 6);
      ctx.fillStyle = e.boss ? "#ff7043" : "#66bb6a";
      ctx.fillRect(e.x, e.y - 9, e.w * Math.max(0, e.hp / e.maxHp), 6);
    });

    // Héroe y Guardián
    const bob = Math.sin(player.walkFrame) * 3;
    drawPixelMatrix(HERO_SPRITE, player.x, player.y + bob, 3, {
      O: "#111", H: "#ffe082", S: "#ffcc99", A: player.armor, C: player.cape, W: player.weapon
    });

    const g = GUARDIANS[player.guardianIdx];
    const ang = Date.now() * 0.0045;
    const gx = player.x + player.w / 2 + Math.cos(ang) * 34;
    const gy = player.y + player.h / 2 + Math.sin(ang) * 34;
    ctx.fillStyle = g.color;
    ctx.beginPath();
    ctx.arc(gx, gy, 8, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = "#fff";
    ctx.lineWidth = 1.5;
    ctx.stroke();

    if (player.atkTimer > 0) {
      ctx.strokeStyle = g.color;
      ctx.lineWidth = 4;
      ctx.beginPath();
      ctx.arc(player.x + player.w / 2, player.y + player.h / 2, player.atkRadius * 0.75, -0.8, 0.8);
      ctx.stroke();
    }

    particles.forEach(p => {
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x, p.y, 5, 5);
    });

    ctx.textAlign = "center";
    ctx.font = "bold 13px monospace";
    floats.forEach(f => {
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

    // HUD superior compacto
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
  }

  function loop() {
    update();
    draw();
    requestAnimationFrame(loop);
  }
  loop();
})();
JS

cat << 'JAVA' > j2me-soltia/src/SoltiaMIDlet.java
import javax.microedition.midlet.*;
import javax.microedition.lcdui.*;
import javax.microedition.lcdui.game.*;
import javax.microedition.media.*;
import javax.microedition.rms.*;

public class SoltiaMIDlet extends MIDlet implements Runnable, CommandListener {
    private SoltiaCanvas canvas;
    private volatile boolean running;
    private Command cmdExit;
    private Command cmdSave;

    public SoltiaMIDlet() {
        canvas = new SoltiaCanvas();
        cmdExit = new Command("Salir", Command.EXIT, 1);
        cmdSave = new Command("Guardar", Command.SCREEN, 2);
        canvas.addCommand(cmdExit);
        canvas.addCommand(cmdSave);
        canvas.setCommandListener(this);
    }

    protected void startApp() {
        Display.getDisplay(this).setCurrent(canvas);
        if (!running) {
            running = true;
            new Thread(this).start();
        }
    }

    protected void pauseApp() {
        running = false;
    }

    protected void destroyApp(boolean unconditional) {
        running = false;
    }

    public void commandAction(Command c, Displayable d) {
        if (c == cmdExit) {
            destroyApp(true);
            notifyDestroyed();
        } else if (c == cmdSave) {
            canvas.saveGame();
        }
    }

    public void run() {
        while (running) {
            long t0 = System.currentTimeMillis();
            canvas.tick();
            canvas.render();
            long dt = System.currentTimeMillis() - t0;
            if (dt < 50) {
                try { Thread.sleep(50 - dt); } catch (InterruptedException ie) {}
            }
        }
    }

    static class SoltiaCanvas extends GameCanvas {
        private int state = 0; // 0=SELECT, 1=PLAY, 2=OVER
        private int heroClass = 0;
        private int px = 40, py = 150;
        private int lv = 1, exp = 0, hp = 160, maxHp = 160, mp = 65, maxMp = 65;
        private int atk = 24, gold = 160, ores = 2, weaponLv = 0, guardian = 0, zone = 0, fury = 0;
        private int ex = 155, ey = 120, ehp = 85, emaxHp = 85;
        private int atkAnim = 0;
        private String msg = "Aldea Soltia - 5:Atacar";

        private static final String[] CLASS_NAMES = {"Caballero", "Lancero", "Místico"};
        private static final int[] CLASS_COLORS = {0x4DA6FF, 0x43A047, 0xAB47BC};
        private static final String[] GUARD_NAMES = {"Ignis", "Undine", "Sylph", "Gnome"};
        private static final int[] GUARD_COLORS = {0xFF5722, 0x29B6F6, 0x66BB6A, 0xD4A359};
        private static final String[] ZONE_NAMES = {"Aldea Soltia", "Bosque", "Ruinas", "Volcán"};

        SoltiaCanvas() {
            super(false);
            loadGame();
        }

        void saveGame() {
            try {
                RecordStore rs = RecordStore.openRecordStore("soltia_save", true);
                String data = lv + "," + hp + "," + maxHp + "," + atk + "," + gold + "," + weaponLv + "," + guardian + "," + zone + "," + ores;
                byte[] b = data.getBytes();
                if (rs.getNumRecords() == 0) rs.addRecord(b, 0, b.length);
                else rs.setRecord(1, b, 0, b.length);
                rs.closeRecordStore();
                msg = "Guardado RMS OK!";
            } catch (Exception e) {
                msg = "Error RMS";
            }
        }

        void loadGame() {
            try {
                RecordStore rs = RecordStore.openRecordStore("soltia_save", false);
                if (rs.getNumRecords() > 0) {
                    String s = new String(rs.getRecord(1));
                    int p1 = s.indexOf(',');
                    if (p1 > 0) {
                        lv = Integer.parseInt(s.substring(0, p1));
                        msg = "Save Nv." + lv + " listo";
                    }
                }
                rs.closeRecordStore();
            } catch (Exception e) {}
        }

        protected void keyPressed(int keyCode) {
            int act = getGameAction(keyCode);
            if (state == 0) {
                if (act == LEFT || keyCode == KEY_NUM4) heroClass = (heroClass + 2) % 3;
                else if (act == RIGHT || keyCode == KEY_NUM6) heroClass = (heroClass + 1) % 3;
                else if (act == FIRE || keyCode == KEY_NUM5) {
                    maxHp = heroClass == 0 ? 160 : (heroClass == 1 ? 140 : 125);
                    hp = maxHp;
                    atk = heroClass == 1 ? 27 : 23;
                    state = 1;
                    msg = CLASS_NAMES[heroClass] + " en Soltia";
                }
            } else if (state == 1) {
                if (act == FIRE || keyCode == KEY_NUM5) doAttack(1, 0);
                else if (keyCode == KEY_NUM1) doAttack(2, 15);
                else if (keyCode == KEY_NUM3) {
                    guardian = (guardian + 1) % 4;
                    msg = "Guardián: " + GUARD_NAMES[guardian];
                } else if (keyCode == KEY_NUM7) {
                    if (gold >= 30) { gold -= 30; hp = Math.min(maxHp, hp + 75); msg = "+75 HP (-30G)"; }
                } else if (keyCode == KEY_NUM9) {
                    int cost = (weaponLv + 1) * 50;
                    if (gold >= cost) { gold -= cost; weaponLv++; msg = "Arma +" + weaponLv; }
                } else if (keyCode == KEY_NUM0 && fury >= 100) {
                    fury = 0;
                    doAttack(4, 0);
                    msg = "FURIA " + GUARD_NAMES[guardian] + "!";
                }
            } else if (state == 2) {
                if (act == FIRE || keyCode == KEY_NUM5) {
                    hp = maxHp;
                    state = 0;
                }
            }
        }

        private void doAttack(int mult, int mpCost) {
            if (mp < mpCost) { msg = "Sin MP"; return; }
            mp -= mpCost;
            atkAnim = 6;
            try { Manager.playTone(72, 60, 80); } catch (Exception e) {}
            if (zone == 0) {
                msg = "Aldea segura. Ve ->";
                return;
            }
            int dx = Math.abs(px - ex);
            int dy = Math.abs(py - ey);
            if (dx < 38 && dy < 38) {
                int dmg = (atk + weaponLv * 6 + guardian * 3) * mult;
                ehp -= dmg;
                fury = Math.min(100, fury + 25);
                msg = "Golpe -" + dmg;
                if (ehp <= 0) {
                    gold += 35;
                    ores += 1;
                    exp += 30;
                    if (exp >= lv * 50) {
                        exp = 0; lv++; maxHp += 22; hp = maxHp; atk += 4;
                        msg = "SUBISTE A NV." + lv + "!";
                    }
                    emaxHp = 75 + zone * 40;
                    ehp = emaxHp;
                    ex = 45 + ((px + 85) % 145);
                    ey = 75 + ((py + 65) % 150);
                }
            }
        }

        void tick() {
            if (state != 1) return;
            int ks = getKeyStates();
            int w = getWidth();
            int h = getHeight();
            if ((ks & UP_PRESSED) != 0) py -= 4;
            if ((ks & DOWN_PRESSED) != 0) py += 4;
            if ((ks & LEFT_PRESSED) != 0) px -= 4;
            if ((ks & RIGHT_PRESSED) != 0) px += 4;

            if (px > w - 18) { zone = (zone + 1) % 4; px = 22; emaxHp = 75 + zone * 40; ehp = emaxHp; }
            if (px < 6) { zone = (zone + 3) % 4; px = w - 26; emaxHp = 75 + zone * 40; ehp = emaxHp; }
            if (py < 44) py = 44;
            if (py > h - 28) py = h - 28;
            if (atkAnim > 0) atkAnim--;
            if (mp < maxMp) mp++;

            if (zone > 0) {
                if (ex < px) ex += 2; else if (ex > px) ex -= 2;
                if (ey < py) ey += 2; else if (ey > py) ey -= 2;
                if (Math.abs(px - ex) < 16 && Math.abs(py - ey) < 16) {
                    hp -= (4 + zone * 3);
                    if (hp <= 0) { hp = 0; state = 2; }
                }
            }
        }

        private void drawHeroSprite(Graphics g, int x, int y) {
            g.setColor(0xFFE082);
            g.fillRect(x + 4, y, 8, 5);
            g.setColor(0xFFCC99);
            g.fillRect(x + 5, y + 4, 6, 4);
            g.setColor(CLASS_COLORS[heroClass]);
            g.fillRect(x + 3, y + 8, 10, 7);
            g.setColor(0xECEFF1);
            g.fillRect(x + 14, y + 5, 2, 10);
            g.setColor(0x263238);
            g.fillRect(x + 4, y + 15, 3, 4);
            g.fillRect(x + 9, y + 15, 3, 4);
        }

        private void drawEnemySprite(Graphics g, int x, int y) {
            g.setColor(0xE53935);
            g.fillRect(x + 3, y, 12, 7);
            g.setColor(0xFFF59D);
            g.fillRect(x + 5, y + 3, 2, 2);
            g.fillRect(x + 11, y + 3, 2, 2);
            g.setColor(0x5D4037);
            g.fillRect(x + 2, y + 7, 14, 8);
            g.setColor(0x212121);
            g.fillRect(x + 4, y + 15, 3, 4);
            g.fillRect(x + 11, y + 15, 3, 4);
        }

        void render() {
            Graphics g = getGraphics();
            int w = getWidth();
            int h = getHeight();
            g.setColor(0x121722);
            g.fillRect(0, 0, w, h);

            if (state == 0) {
                g.setColor(0xFFD54F);
                g.drawString("WIND OF SOLTIA J2ME", w / 2, 20, Graphics.TOP | Graphics.HCENTER);
                drawHeroSprite(g, w / 2 - 8, 52);
                g.setColor(0xFFFFFF);
                g.drawString("< " + CLASS_NAMES[heroClass] + " >", w / 2, 82, Graphics.TOP | Graphics.HCENTER);
                g.setColor(0x90CAF9);
                g.drawString("5/FIRE: Iniciar", w / 2, 116, Graphics.TOP | Graphics.HCENTER);
                g.drawString("1:Hab 3:Guard 7:Poc 9:Forja", w / 2, 142, Graphics.TOP | Graphics.HCENTER);
                flushGraphics();
                return;
            }

            g.setColor(zone == 0 ? 0x2E5A30 : (zone == 1 ? 0x1B3B22 : (zone == 2 ? 0x3F3932 : 0x421D18)));
            g.fillRect(0, 40, w, h - 60);

            // Camino de tierra
            g.setColor(zone == 0 ? 0xB89664 : 0x6E5536);
            g.fillRect(0, (h / 2) - 6, w, 12);

            if (zone == 0) {
                // Casas de Aldea Soltia
                g.setColor(0xB71C1C);
                g.fillRect(36, 56, 36, 14);
                g.setColor(0xECEFF1);
                g.fillRect(40, 70, 28, 16);

                g.setColor(0x1565C0);
                g.fillRect(112, 56, 36, 14);
                g.setColor(0xECEFF1);
                g.fillRect(116, 70, 28, 16);
            }

            drawHeroSprite(g, px, py);
            g.setColor(GUARD_COLORS[guardian]);
            g.fillArc(px + 15, py - 4, 6, 6, 0, 360);
            if (atkAnim > 0) {
                g.setColor(GUARD_COLORS[guardian]);
                g.drawArc(px - 8, py - 8, 34, 34, -60, 120);
            }

            if (zone > 0) {
                drawEnemySprite(g, ex, ey);
                g.setColor(0x66BB6A);
                g.fillRect(ex, ey - 5, (18 * Math.max(0, ehp)) / emaxHp, 3);
            }

            g.setColor(0x0B0E17);
            g.fillRect(0, 0, w, 40);
            g.setColor(0xFFD54F);
            g.drawString("Nv" + lv + " +" + weaponLv + " " + ZONE_NAMES[zone], 4, 2, Graphics.TOP | Graphics.LEFT);
            g.setColor(0xEF5350);
            g.drawString("HP:" + hp + "/" + maxHp + " G:" + gold, 4, 20, Graphics.TOP | Graphics.LEFT);

            g.setColor(0x0B0E17);
            g.fillRect(0, h - 20, w, 20);
            g.setColor(0xECEFF1);
            g.drawString(msg, 4, h - 18, Graphics.TOP | Graphics.LEFT);

            if (state == 2) {
                g.setColor(0xEF5350);
                g.drawString("GAME OVER - Pulsa 5", w / 2, h / 2, Graphics.TOP | Graphics.HCENTER);
            }
            flushGraphics();
        }
    }
}
JAVA

npx cap sync android
git add .
git commit -m "Upgrade pixel sprites, village stations, boss telegraphs and J2ME visuals"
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

ls -lh "$OUT_DIR/WindOfSoltia-v1.0."*
