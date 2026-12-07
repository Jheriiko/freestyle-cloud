#!/data/data/com.termux/files/usr/bin/bash
set -e

PROJECT_DIR="$HOME/wind-of-soltia-apk"
REPO_NAME="wind-of-soltia-apk"
OUT_DIR="/sdcard/Download"
mkdir -p "$OUT_DIR"

echo "=== 1. Verificando dependencias de Termux ==="
for pkg in git gh nodejs; do
  if ! command -v "$pkg" >/dev/null 2>&1; then
    pkg install -y "$pkg"
  fi
done

if ! gh auth status >/dev/null 2>&1; then
  echo "ERROR: gh CLI no está autenticado. Ejecuta 'gh auth login' primero."
  exit 1
fi

rm -rf "$PROJECT_DIR"
mkdir -p "$PROJECT_DIR/www" "$PROJECT_DIR/j2me-soltia/src" "$PROJECT_DIR/.github/workflows"
cd "$PROJECT_DIR"

echo "=== 2. Generando motor HTML5 Canvas (Versión Android APK) ==="
cat << 'HTML' > www/index.html
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
<title>Heroes Lore: Wind of Soltia</title>
<style>
  * { box-sizing: border-box; user-select: none; -webkit-user-select: none; margin: 0; padding: 0; }
  html, body { width: 100%; height: 100%; background: #0c0e14; color: #f3e9d2; font-family: monospace; overflow: hidden; }
  #gameCanvas { display: block; width: 100vw; height: 100vh; image-rendering: pixelated; }
  .hud-touch { position: fixed; inset: 0; pointer-events: none; }
  .dpad { position: fixed; left: 18px; bottom: 18px; width: 144px; height: 144px; pointer-events: auto; }
  .btn-dir { position: absolute; width: 46px; height: 46px; background: rgba(25,32,48,0.72); border: 2px solid #c9a45c; color: #f3e9d2; border-radius: 10px; font-size: 18px; font-weight: bold; }
  .btn-dir:active { background: rgba(201,164,92,0.55); }
  #btnUp { left: 49px; top: 0; }
  #btnDown { left: 49px; bottom: 0; }
  #btnLeft { left: 0; top: 49px; }
  #btnRight { right: 0; top: 49px; }
  .actions { position: fixed; right: 18px; bottom: 18px; width: 190px; height: 150px; pointer-events: auto; }
  .btn-act { position: absolute; border-radius: 50%; border: 2px solid #e0b866; color: #fff; font-weight: bold; font-size: 13px; background: rgba(34,24,42,0.78); }
  .btn-act:active { transform: scale(0.94); }
  #btnAtk { right: 6px; bottom: 6px; width: 68px; height: 68px; background: rgba(165,42,42,0.85); }
  #btnSkill1 { right: 84px; bottom: 14px; width: 50px; height: 50px; background: rgba(35,95,165,0.82); }
  #btnSkill2 { right: 72px; bottom: 76px; width: 50px; height: 50px; background: rgba(135,55,165,0.82); }
  #btnFury { right: 12px; bottom: 84px; width: 52px; height: 52px; background: rgba(205,125,20,0.88); }
  .top-bar { position: fixed; top: 8px; right: 12px; display: flex; gap: 6px; pointer-events: auto; }
  .btn-top { background: rgba(18,22,33,0.85); border: 1px solid #c9a45c; color: #f3e9d2; padding: 6px 10px; border-radius: 6px; font-size: 12px; }
</style>
</head>
<body>
<canvas id="gameCanvas"></canvas>
<div class="hud-touch">
  <div class="top-bar">
    <button class="btn-top" id="btnPotion">Poción HP</button>
    <button class="btn-top" id="btnGuard">Guardián</button>
    <button class="btn-top" id="btnForge">Forja +1</button>
    <button class="btn-top" id="btnCheat">Veterano</button>
  </div>
  <div class="dpad">
    <button class="btn-dir" id="btnUp">▲</button>
    <button class="btn-dir" id="btnDown">▼</button>
    <button class="btn-dir" id="btnLeft">◄</button>
    <button class="btn-dir" id="btnRight">►</button>
  </div>
  <div class="actions">
    <button class="btn-act" id="btnAtk">ATK</button>
    <button class="btn-act" id="btnSkill1">HAB 1</button>
    <button class="btn-act" id="btnSkill2">HAB 2</button>
    <button class="btn-act" id="btnFury">FURIA</button>
  </div>
</div>
<script src="game.js"></script>
</body>
</html>
HTML

cat << 'JS' > www/game.js
(() => {
  const canvas = document.getElementById("gameCanvas");
  const ctx = canvas.getContext("2d");
  function resize() {
    canvas.width = window.innerWidth;
    canvas.height = window.innerHeight;
  }
  window.addEventListener("resize", resize);
  resize();

  // Audio chiptune Web Audio
  let audioCtx = null;
  function tone(freq, dur = 0.08, type = "square", vol = 0.05) {
    try {
      if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
      const osc = audioCtx.createOscillator();
      const gain = audioCtx.createGain();
      osc.type = type;
      osc.frequency.value = freq;
      gain.gain.value = vol;
      osc.connect(gain);
      gain.connect(audioCtx.destination);
      osc.start();
      osc.stop(audioCtx.currentTime + dur);
    } catch (_) {}
  }

  const CLASSES = [
    { name: "Caballero Espada", hp: 160, mp: 60, atk: 24, def: 14, spd: 3.1, color: "#4da6ff" },
    { name: "Lancero del Viento", hp: 135, mp: 75, atk: 27, def: 10, spd: 3.7, color: "#5cd68d" },
    { name: "Espadachín Místico", hp: 120, mp: 110, atk: 22, def: 9, spd: 3.3, color: "#c27dff" }
  ];

  const GUARDIANS = [
    { name: "Ignis (Fuego)", color: "#ff5722", bonusAtk: 8, skill: "Llamarada" },
    { name: "Undine (Agua)", color: "#29b6f6", bonusAtk: 5, skill: "Oleada Gélida" },
    { name: "Sylph (Viento)", color: "#66bb6a", bonusAtk: 6, skill: "Ciclón Cortante" },
    { name: "Gnome (Tierra)", color: "#d4a359", bonusAtk: 7, skill: "Sismo Rúnico" }
  ];

  const ZONES = [
    { name: "Aldea Soltia", bg: "#29472b", accent: "#3b663d", safe: true },
    { name: "Bosque Susurros", bg: "#1b3822", accent: "#285232", safe: false },
    { name: "Ruinas Antiguas", bg: "#3a352f", accent: "#544c43", safe: false },
    { name: "Caverna Volcánica", bg: "#3b1c18", accent: "#5c2922", safe: false }
  ];

  let state = "SELECT"; // SELECT, PLAY, GAMEOVER
  let selectedClass = 0;
  let cheatMode = false;

  const player = {
    x: 200, y: 200, w: 26, h: 26, dir: "down",
    lv: 1, exp: 0, nextExp: 50,
    hp: 160, maxHp: 160, mp: 60, maxMp: 60,
    atk: 24, def: 14, spd: 3.1, weaponLv: 0,
    gold: 150, potions: 3, ores: 2,
    fury: 0, guardianIdx: 0, zoneIdx: 0,
    chapter: 1, kills: 0, atkTimer: 0, invuln: 0
  };

  let enemies = [];
  let floats = [];
  let particles = [];
  const keys = {};

  function addFloat(x, y, text, color = "#fff") {
    floats.push({ x, y, text, color, life: 45 });
  }

  function spawnZoneEnemies() {
    enemies = [];
    const z = ZONES[player.zoneIdx];
    if (z.safe) return;
    const count = 4 + player.zoneIdx * 2;
    for (let i = 0; i < count; i++) {
      const isBoss = i === count - 1 && player.zoneIdx >= 1;
      enemies.push({
        x: 160 + Math.random() * (canvas.width - 260),
        y: 110 + Math.random() * (canvas.height - 200),
        w: isBoss ? 40 : 24,
        h: isBoss ? 40 : 24,
        hp: (45 + player.zoneIdx * 35) * (isBoss ? 3 : 1),
        maxHp: (45 + player.zoneIdx * 35) * (isBoss ? 3 : 1),
        atk: 10 + player.zoneIdx * 6 + (isBoss ? 8 : 0),
        spd: isBoss ? 1.4 : 1.7 + Math.random() * 0.5,
        boss: isBoss,
        name: isBoss ? `Guardián Corrupto Cap.${player.zoneIdx}` : "Bestia de Soltia",
        cd: 0
      });
    }
  }

  function startGame(idx) {
    const c = CLASSES[idx];
    Object.assign(player, {
      x: canvas.width * 0.3, y: canvas.height * 0.5,
      lv: 1, exp: 0, nextExp: 50,
      hp: c.hp, maxHp: c.hp, mp: c.mp, maxMp: c.mp,
      atk: c.atk, def: c.def, spd: c.spd, weaponLv: 0,
      gold: 150, potions: 3, ores: 2, fury: 0,
      guardianIdx: 0, zoneIdx: 0, chapter: 1, kills: 0, color: c.color, className: c.name
    });
    state = "PLAY";
    spawnZoneEnemies();
    tone(523, 0.12);
    addFloat(player.x, player.y - 20, "¡Aventura iniciada!", "#ffe082");
  }

  function attack(mult = 1, radius = 58, mpCost = 0) {
    if (state !== "PLAY") return;
    if (mpCost > 0 && !cheatMode) {
      if (player.mp < mpCost) {
        addFloat(player.x, player.y - 16, "Sin MP", "#ff8a80");
        return;
      }
      player.mp -= mpCost;
    }
    player.atkTimer = 10;
    const g = GUARDIANS[player.guardianIdx];
    const baseDmg = (player.atk + g.bonusAtk + player.weaponLv * 6) * mult * (cheatMode ? 5 : 1);
    tone(mult > 1 ? 660 : 330, 0.09);

    for (let i = 0; i < 10; i++) {
      particles.push({
        x: player.x + 13, y: player.y + 13,
        vx: (Math.random() - 0.5) * 6, vy: (Math.random() - 0.5) * 6,
        color: g.color, life: 18
      });
    }

    enemies.forEach(e => {
      const dx = (e.x + e.w / 2) - (player.x + player.w / 2);
      const dy = (e.y + e.h / 2) - (player.y + player.h / 2);
      if (Math.hypot(dx, dy) <= radius + e.w / 2) {
        const dmg = Math.max(1, Math.round(baseDmg + Math.random() * 6));
        e.hp -= dmg;
        player.fury = Math.min(100, player.fury + 14);
        addFloat(e.x, e.y - 10, `-${dmg}`, g.color);
      }
    });

    enemies = enemies.filter(e => {
      if (e.hp <= 0) {
        player.exp += e.boss ? 90 : 25;
        player.gold += e.boss ? 120 : 22;
        player.ores += e.boss ? 2 : (Math.random() < 0.45 ? 1 : 0);
        player.kills++;
        if (e.boss && player.chapter < 4) {
          player.chapter++;
          addFloat(player.x, player.y - 36, `¡Capítulo ${player.chapter} desbloqueado!`, "#ffd54f");
        }
        while (player.exp >= player.nextExp) {
          player.exp -= player.nextExp;
          player.lv++;
          player.nextExp = Math.round(player.nextExp * 1.45);
          player.maxHp += 24; player.hp = player.maxHp;
          player.maxMp += 12; player.mp = player.maxMp;
          player.atk += 5; player.def += 3;
          tone(784, 0.18);
          addFloat(player.x, player.y - 26, `¡NIVEL ${player.lv}!`, "#81c784");
        }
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

  document.getElementById("btnAtk").onclick = () => attack(1, 56, 0);
  document.getElementById("btnSkill1").onclick = () => attack(1.75, 82, 15);
  document.getElementById("btnSkill2").onclick = () => attack(2.3, 105, 25);
  document.getElementById("btnFury").onclick = () => {
    if (player.fury < 100 && !cheatMode) {
      addFloat(player.x, player.y - 16, `Furia ${player.fury}%`, "#ffb74d");
      return;
    }
    player.fury = 0;
    attack(4.2, 260, 0);
    addFloat(player.x, player.y - 28, `¡INVOCACIÓN: ${GUARDIANS[player.guardianIdx].name}!`, "#ffd54f");
  };

  document.getElementById("btnPotion").onclick = () => {
    if (state !== "PLAY") return;
    if (player.potions > 0 || cheatMode) {
      if (!cheatMode) player.potions--;
      player.hp = Math.min(player.maxHp, player.hp + 90);
      player.mp = Math.min(player.maxMp, player.mp + 45);
      tone(587, 0.12);
      addFloat(player.x, player.y - 18, "+90 HP / +45 MP", "#80cbc4");
    } else if (player.gold >= 30) {
      player.gold -= 30;
      player.potions++;
      addFloat(player.x, player.y - 18, "Poción comprada (-30G)", "#fff59d");
    }
  };

  document.getElementById("btnGuard").onclick = () => {
    if (state !== "PLAY") return;
    player.guardianIdx = (player.guardianIdx + 1) % GUARDIANS.length;
    addFloat(player.x, player.y - 20, GUARDIANS[player.guardianIdx].name, GUARDIANS[player.guardianIdx].color);
  };

  document.getElementById("btnForge").onclick = () => {
    if (state !== "PLAY") return;
    const costGold = (player.weaponLv + 1) * 50;
    if (player.weaponLv >= 9) return;
    if (cheatMode || (player.gold >= costGold && player.ores >= 1)) {
      if (!cheatMode) { player.gold -= costGold; player.ores--; }
      player.weaponLv++;
      tone(880, 0.15);
      addFloat(player.x, player.y - 22, `¡Arma forjada +${player.weaponLv}!`, "#ffd54f");
    } else {
      addFloat(player.x, player.y - 22, `Requiere ${costGold}G + 1 Mineral`, "#ffab91");
    }
  };

  document.getElementById("btnCheat").onclick = () => {
    cheatMode = !cheatMode;
    if (cheatMode) {
      player.gold = 99999;
      player.hp = player.maxHp;
      player.mp = player.maxMp;
    }
    addFloat(player.x, player.y - 22, cheatMode ? "Modo Veterano ON" : "Modo Clásico", "#ce93d8");
  };

  window.addEventListener("keydown", e => {
    keys[e.key] = true;
    if (state === "SELECT") {
      if (e.key === "ArrowRight") selectedClass = (selectedClass + 1) % 3;
      if (e.key === "ArrowLeft") selectedClass = (selectedClass + 2) % 3;
      if (e.key === "Enter" || e.key === " ") startGame(selectedClass);
    } else if (state === "PLAY") {
      if (e.key === " " || e.key === "j") attack(1, 56, 0);
      if (e.key === "k") attack(1.75, 82, 15);
    } else if (state === "GAMEOVER" && (e.key === "Enter" || e.key === " ")) {
      state = "SELECT";
    }
  });
  window.addEventListener("keyup", e => { keys[e.key] = false; });

  canvas.addEventListener("click", e => {
    if (state === "SELECT") {
      const idx = Math.min(2, Math.floor((e.clientX / canvas.width) * 3));
      startGame(idx);
    } else if (state === "GAMEOVER") {
      state = "SELECT";
    }
  });

  function update() {
    if (state !== "PLAY") return;
    if (cheatMode) { player.mp = player.maxMp; }
    else { player.mp = Math.min(player.maxMp, player.mp + 0.04); }

    let dx = 0, dy = 0;
    if (keys["ArrowUp"] || keys["w"]) { dy -= 1; player.dir = "up"; }
    if (keys["ArrowDown"] || keys["s"]) { dy += 1; player.dir = "down"; }
    if (keys["ArrowLeft"] || keys["a"]) { dx -= 1; player.dir = "left"; }
    if (keys["ArrowRight"] || keys["d"]) { dx += 1; player.dir = "right"; }
    if (dx || dy) {
      const len = Math.hypot(dx, dy);
      player.x += (dx / len) * player.spd;
      player.y += (dy / len) * player.spd;
    }

    // Cambio de zona por bordes horizontales
    if (player.x > canvas.width - 32) {
      player.zoneIdx = (player.zoneIdx + 1) % ZONES.length;
      player.x = 46;
      spawnZoneEnemies();
    } else if (player.x < 16) {
      player.zoneIdx = (player.zoneIdx + ZONES.length - 1) % ZONES.length;
      player.x = canvas.width - 56;
      spawnZoneEnemies();
    }
    player.y = Math.max(66, Math.min(canvas.height - 40, player.y));

    if (player.atkTimer > 0) player.atkTimer--;
    if (player.invuln > 0) player.invuln--;

    enemies.forEach(e => {
      const vx = player.x - e.x;
      const vy = player.y - e.y;
      const dist = Math.hypot(vx, vy) || 1;
      if (dist > 24) {
        e.x += (vx / dist) * e.spd;
        e.y += (vy / dist) * e.spd;
      } else if (player.invuln <= 0) {
        const dmg = Math.max(2, e.atk - Math.floor(player.def * 0.5));
        player.hp -= dmg;
        player.invuln = 35;
        tone(140, 0.14, "sawtooth");
        addFloat(player.x, player.y - 14, `-${dmg}`, "#ef5350");
        if (player.hp <= 0) state = "GAMEOVER";
      }
    });

    floats.forEach(f => { f.y -= 0.7; f.life--; });
    floats = floats.filter(f => f.life > 0);
    particles.forEach(p => { p.x += p.vx; p.y += p.vy; p.life--; });
    particles = particles.filter(p => p.life > 0);
  }

  function draw() {
    ctx.clearRect(0, 0, canvas.width, canvas.height);

    if (state === "SELECT") {
      ctx.fillStyle = "#121622";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.fillStyle = "#ffd54f";
      ctx.font = "bold 24px monospace";
      ctx.textAlign = "center";
      ctx.fillText("HEROES LORE: WIND OF SOLTIA", canvas.width / 2, 54);
      ctx.fillStyle = "#cfd8dc";
      ctx.font = "14px monospace";
      ctx.fillText("Toca un Guerrero para iniciar la aventura", canvas.width / 2, 82);

      CLASSES.forEach((c, i) => {
        const cardW = Math.min(220, (canvas.width - 60) / 3);
        const x = (canvas.width / 2) - (cardW * 1.5 + 12) + i * (cardW + 12);
        const y = 115;
        ctx.fillStyle = "#1e2638";
        ctx.strokeStyle = c.color;
        ctx.lineWidth = 3;
        ctx.fillRect(x, y, cardW, 185);
        ctx.strokeRect(x, y, cardW, 185);

        ctx.fillStyle = c.color;
        ctx.fillRect(x + cardW / 2 - 16, y + 22, 32, 32);
        ctx.fillStyle = "#fff";
        ctx.font = "bold 13px monospace";
        ctx.fillText(c.name, x + cardW / 2, y + 76);
        ctx.font = "12px monospace";
        ctx.fillStyle = "#b0bec5";
        ctx.fillText(`HP:${c.hp} MP:${c.mp}`, x + cardW / 2, y + 104);
        ctx.fillText(`ATK:${c.atk} DEF:${c.def}`, x + cardW / 2, y + 126);
        ctx.fillStyle = "#ffe082";
        ctx.fillText("[ SELECCIONAR ]", x + cardW / 2, y + 162);
      });
      return;
    }

    const z = ZONES[player.zoneIdx];
    ctx.fillStyle = z.bg;
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    // Baldosas decorativas
    ctx.fillStyle = z.accent;
    for (let gx = 32; gx < canvas.width; gx += 64) {
      for (let gy = 72; gy < canvas.height; gy += 64) {
        ctx.fillRect(gx, gy, 18, 18);
      }
    }

    // Portales de borde
    ctx.fillStyle = "rgba(255,213,79,0.28)";
    ctx.fillRect(0, 70, 14, canvas.height - 70);
    ctx.fillRect(canvas.width - 14, 70, 14, canvas.height - 70);

    // Jugador
    const g = GUARDIANS[player.guardianIdx];
    ctx.fillStyle = player.color;
    ctx.fillRect(player.x, player.y, player.w, player.h);
    ctx.strokeStyle = "#fff";
    ctx.lineWidth = 2;
    ctx.strokeRect(player.x, player.y, player.w, player.h);

    // Guardián elemental orbitando
    const ang = Date.now() * 0.004;
    ctx.fillStyle = g.color;
    ctx.beginPath();
    ctx.arc(player.x + 13 + Math.cos(ang) * 22, player.y + 13 + Math.sin(ang) * 22, 6, 0, Math.PI * 2);
    ctx.fill();

    if (player.atkTimer > 0) {
      ctx.strokeStyle = g.color;
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.arc(player.x + 13, player.y + 13, 44, 0, Math.PI * 2);
      ctx.stroke();
    }

    // Enemigos
    enemies.forEach(e => {
      ctx.fillStyle = e.boss ? "#ff7043" : "#e53935";
      ctx.fillRect(e.x, e.y, e.w, e.h);
      ctx.fillStyle = "#111";
      ctx.fillRect(e.x, e.y - 8, e.w, 5);
      ctx.fillStyle = "#66bb6a";
      ctx.fillRect(e.x, e.y - 8, e.w * Math.max(0, e.hp / e.maxHp), 5);
    });

    particles.forEach(p => {
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x, p.y, 4, 4);
    });

    ctx.textAlign = "center";
    ctx.font = "bold 13px monospace";
    floats.forEach(f => {
      ctx.fillStyle = f.color;
      ctx.fillText(f.text, f.x + 12, f.y);
    });

    // HUD Superior
    ctx.fillStyle = "rgba(12,15,24,0.88)";
    ctx.fillRect(0, 0, canvas.width, 58);
    ctx.textAlign = "left";
    ctx.fillStyle = "#ffd54f";
    ctx.font = "bold 13px monospace";
    ctx.fillText(`Nv.${player.lv} ${player.className} (+${player.weaponLv}) | Cap.${player.chapter}: ${z.name}`, 12, 18);

    // Barras HP / MP / Furia
    ctx.fillStyle = "#333";
    ctx.fillRect(12, 26, 120, 10);
    ctx.fillStyle = "#ef5350";
    ctx.fillRect(12, 26, 120 * Math.max(0, player.hp / player.maxHp), 10);

    ctx.fillStyle = "#333";
    ctx.fillRect(140, 26, 100, 10);
    ctx.fillStyle = "#42a5f5";
    ctx.fillRect(140, 26, 100 * Math.max(0, player.mp / player.maxMp), 10);

    ctx.fillStyle = "#333";
    ctx.fillRect(248, 26, 80, 10);
    ctx.fillStyle = "#ffa726";
    ctx.fillRect(248, 26, 80 * (player.fury / 100), 10);

    ctx.fillStyle = "#eceff1";
    ctx.font = "11px monospace";
    ctx.fillText(`Oro:${player.gold}  Min:${player.ores}  Poc:${player.potions}  Guardián:${g.name}`, 12, 50);

    if (state === "GAMEOVER") {
      ctx.fillStyle = "rgba(0,0,0,0.75)";
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.fillStyle = "#ef5350";
      ctx.font = "bold 28px monospace";
      ctx.textAlign = "center";
      ctx.fillText("HAS CAÍDO EN SOLTIA", canvas.width / 2, canvas.height / 2 - 12);
      ctx.fillStyle = "#fff";
      ctx.font = "14px monospace";
      ctx.fillText("Toca la pantalla para volver a elegir héroe", canvas.width / 2, canvas.height / 2 + 22);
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

echo "=== 3. Inicializando Capacitor Android ==="
cat << 'JSON' > package.json
{
  "name": "wind-of-soltia",
  "version": "1.0.0",
  "private": true,
  "dependencies": {
    "@capacitor/android": "^6.1.2",
    "@capacitor/cli": "^6.1.2",
    "@capacitor/core": "^6.1.2"
  }
}
JSON

cat << 'JSON' > capacitor.config.json
{
  "appId": "com.soltia.heroeslore",
  "appName": "Wind of Soltia",
  "webDir": "www",
  "bundledWebRuntime": false
}
JSON

npm install --no-audit --no-fund
npx cap add android

# Forzar orientación horizontal (landscape) en AndroidManifest.xml
MANIFEST="android/app/src/main/AndroidManifest.xml"
if [ -f "$MANIFEST" ]; then
  sed -i 's/android:name=".MainActivity"/android:name=".MainActivity" android:screenOrientation="landscape"/' "$MANIFEST"
fi

echo "=== 4. Generando versión clásica J2ME (MIDP 2.0 / CLDC 1.1) ==="
cat << 'JAVA' > j2me-soltia/src/SoltiaMIDlet.java
import javax.microedition.midlet.*;
import javax.microedition.lcdui.*;
import javax.microedition.lcdui.game.*;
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
        private int px = 110, py = 150;
        private int lv = 1, exp = 0, hp = 150, maxHp = 150, mp = 60, maxMp = 60;
        private int atk = 22, gold = 120, weaponLv = 0, guardian = 0, zone = 0, fury = 0;
        private int ex = 160, ey = 90, ehp = 80, emaxHp = 80;
        private int atkAnim = 0;
        private String msg = "Bienvenido a Soltia";

        private static final String[] CLASS_NAMES = {"Caballero", "Lancero", "Místico"};
        private static final String[] GUARD_NAMES = {"Ignis", "Undine", "Sylph", "Gnome"};
        private static final int[] GUARD_COLORS = {0xFF5722, 0x29B6F6, 0x66BB6A, 0xD4A359};
        private static final String[] ZONE_NAMES = {"Aldea Soltia", "Bosque Susurros", "Ruinas Antiguas", "Volcán Oscuro"};

        SoltiaCanvas() {
            super(false);
            loadGame();
        }

        void saveGame() {
            try {
                RecordStore rs = RecordStore.openRecordStore("soltia_save", true);
                String data = lv + "," + hp + "," + maxHp + "," + atk + "," + gold + "," + weaponLv + "," + guardian + "," + zone;
                byte[] b = data.getBytes();
                if (rs.getNumRecords() == 0) rs.addRecord(b, 0, b.length);
                else rs.setRecord(1, b, 0, b.length);
                rs.closeRecordStore();
                msg = "Partida guardada!";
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
                    maxHp = heroClass == 0 ? 160 : (heroClass == 1 ? 135 : 120);
                    hp = maxHp;
                    atk = heroClass == 1 ? 26 : 22;
                    state = 1;
                    msg = CLASS_NAMES[heroClass] + " listo!";
                }
            } else if (state == 1) {
                if (act == FIRE || keyCode == KEY_NUM5) doAttack(1, 0);
                else if (keyCode == KEY_NUM1) doAttack(2, 15);
                else if (keyCode == KEY_NUM3) {
                    guardian = (guardian + 1) % 4;
                    msg = "Guardián: " + GUARD_NAMES[guardian];
                } else if (keyCode == KEY_NUM7) {
                    if (gold >= 30) { gold -= 30; hp = Math.min(maxHp, hp + 70); msg = "+70 HP (-30G)"; }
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
            if (zone == 0) return;
            int dx = Math.abs(px - ex);
            int dy = Math.abs(py - ey);
            if (dx < 36 && dy < 36) {
                int dmg = (atk + weaponLv * 6 + guardian * 3) * mult;
                ehp -= dmg;
                fury = Math.min(100, fury + 20);
                msg = "Golpe -" + dmg;
                if (ehp <= 0) {
                    gold += 35;
                    exp += 30;
                    if (exp >= lv * 50) {
                        exp = 0; lv++; maxHp += 20; hp = maxHp; atk += 4;
                        msg = "SUBISTE A NV." + lv + "!";
                    }
                    emaxHp = 70 + zone * 40;
                    ehp = emaxHp;
                    ex = 40 + ((px + 90) % 150);
                    ey = 70 + ((py + 70) % 160);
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

            if (px > w - 18) { zone = (zone + 1) % 4; px = 22; emaxHp = 70 + zone * 40; ehp = emaxHp; }
            if (px < 6) { zone = (zone + 3) % 4; px = w - 26; emaxHp = 70 + zone * 40; ehp = emaxHp; }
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

        void render() {
            Graphics g = getGraphics();
            int w = getWidth();
            int h = getHeight();
            g.setColor(0x141926);
            g.fillRect(0, 0, w, h);

            if (state == 0) {
                g.setColor(0xFFD54F);
                g.drawString("WIND OF SOLTIA J2ME", w / 2, 24, Graphics.TOP | Graphics.HCENTER);
                g.setColor(0xFFFFFF);
                g.drawString("< " + CLASS_NAMES[heroClass] + " >", w / 2, 85, Graphics.TOP | Graphics.HCENTER);
                g.setColor(0x90CAF9);
                g.drawString("Pulsa 5 / FIRE para jugar", w / 2, 130, Graphics.TOP | Graphics.HCENTER);
                g.drawString("1:Hab 3:Guard 7:Poc 9:Forja", w / 2, 165, Graphics.TOP | Graphics.HCENTER);
                flushGraphics();
                return;
            }

            g.setColor(zone == 0 ? 0x264628 : (zone == 1 ? 0x1A3620 : (zone == 2 ? 0x3A342E : 0x3D1C18)));
            g.fillRect(0, 40, w, h - 60);

            // Héroe
            g.setColor(0x4DA6FF);
            g.fillRect(px, py, 16, 16);
            g.setColor(GUARD_COLORS[guardian]);
            g.fillArc(px + 14, py - 4, 7, 7, 0, 360);
            if (atkAnim > 0) {
                g.drawArc(px - 10, py - 10, 36, 36, 0, 360);
            }

            // Enemigo
            if (zone > 0) {
                g.setColor(0xE53935);
                g.fillRect(ex, ey, 18, 18);
                g.setColor(0x66BB6A);
                g.fillRect(ex, ey - 5, (18 * Math.max(0, ehp)) / emaxHp, 3);
            }

            // HUD
            g.setColor(0x0D111A);
            g.fillRect(0, 0, w, 40);
            g.setColor(0xFFD54F);
            g.drawString("Nv" + lv + " +" + weaponLv + " " + ZONE_NAMES[zone], 4, 2, Graphics.TOP | Graphics.LEFT);
            g.setColor(0xEF5350);
            g.drawString("HP:" + hp + "/" + maxHp + " G:" + gold, 4, 20, Graphics.TOP | Graphics.LEFT);

            g.setColor(0x0D111A);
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

cat << 'MF' > j2me-soltia/MANIFEST.MF
Manifest-Version: 1.0
MIDlet-Name: Wind of Soltia
MIDlet-Version: 1.0.0
MIDlet-Vendor: SoltiaRetro
MIDlet-1: Wind of Soltia, , SoltiaMIDlet
MicroEdition-Profile: MIDP-2.0
MicroEdition-Configuration: CLDC-1.1
MF

echo "=== 5. Configurando GitHub Actions (APK + J2ME JAR/JAD) ==="
cat << 'YAML' > .github/workflows/build-apk.yml
name: Build Wind of Soltia APK and J2ME

on:
  push:
    branches: [ main, master ]
  workflow_dispatch:

jobs:
  build-android:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: actions/setup-node@v4
        with:
          node-version: '20'
      - run: npm install
      - run: npx cap sync android
      - name: Build Debug APK
        working-directory: android
        run: |
          chmod +x gradlew
          ./gradlew assembleDebug
      - uses: actions/upload-artifact@v4
        with:
          name: WindOfSoltia-APK
          path: android/app/build/outputs/apk/debug/app-debug.apk

  build-j2me:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '8'
      - name: Download J2ME Stubs and ProGuard
        run: |
          mkdir -p j2me-tools j2me-soltia/build/classes j2me-soltia/build/preverified j2me-soltia/dist
          curl -fL "https://repo1.maven.org/maven2/org/microemu/cldcapi11/2.0.4/cldcapi11-2.0.4.jar" -o j2me-tools/cldcapi11.jar
          curl -fL "https://repo1.maven.org/maven2/org/microemu/midpapi20/2.0.4/midpapi20-2.0.4.jar" -o j2me-tools/midpapi20.jar
          curl -fL "https://repo1.maven.org/maven2/net/sf/proguard/proguard-base/6.2.2/proguard-base-6.2.2.jar" -o j2me-tools/proguard.jar
      - name: Compile, Preverify and Package JAR/JAD
        run: |
          javac -source 1.3 -target 1.3 \
            -bootclasspath j2me-tools/cldcapi11.jar:j2me-tools/midpapi20.jar \
            -d j2me-soltia/build/classes \
            j2me-soltia/src/SoltiaMIDlet.java

          jar cf j2me-soltia/build/unverified.jar -C j2me-soltia/build/classes .

          java -jar j2me-tools/proguard.jar \
            -injars j2me-soltia/build/unverified.jar \
            -outjars j2me-soltia/dist/WindOfSoltia-v1.0.jar \
            -libraryjars j2me-tools/cldcapi11.jar \
            -libraryjars j2me-tools/midpapi20.jar \
            -microedition \
            -dontoptimize \
            -dontobfuscate \
            -keep "public class SoltiaMIDlet extends javax.microedition.midlet.MIDlet"

          mkdir -p j2me-soltia/build/repack
          cd j2me-soltia/build/repack
          jar xf ../../dist/WindOfSoltia-v1.0.jar
          cd ../../..
          jar cfm j2me-soltia/dist/WindOfSoltia-v1.0.jar j2me-soltia/MANIFEST.MF -C j2me-soltia/build/repack .

          JAR_SIZE=$(stat -c%s j2me-soltia/dist/WindOfSoltia-v1.0.jar)
          cat << JAD > j2me-soltia/dist/WindOfSoltia-v1.0.jad
          MIDlet-Name: Wind of Soltia
          MIDlet-Version: 1.0.0
          MIDlet-Vendor: SoltiaRetro
          MIDlet-1: Wind of Soltia, , SoltiaMIDlet
          MIDlet-Jar-URL: WindOfSoltia-v1.0.jar
          MIDlet-Jar-Size: ${JAR_SIZE}
          MicroEdition-Profile: MIDP-2.0
          MicroEdition-Configuration: CLDC-1.1
          JAD
      - uses: actions/upload-artifact@v4
        with:
          name: WindOfSoltia-J2ME
          path: |
            j2me-soltia/dist/WindOfSoltia-v1.0.jar
            j2me-soltia/dist/WindOfSoltia-v1.0.jad
YAML

echo "=== 6. Subiendo a GitHub y lanzando compilación ==="
cat << 'GITIGNORE' > .gitignore
node_modules/
j2me-tools/
GITIGNORE

git init -b main
git add .
git commit -m "Heroes Lore: Wind of Soltia v1.0 (APK + J2ME)"

GH_USER=$(gh api user -q .login)
if ! gh repo view "$GH_USER/$REPO_NAME" >/dev/null 2>&1; then
  gh repo create "$REPO_NAME" --public --source=. --remote=origin --push
else
  git remote add origin "https://github.com/$GH_USER/$REPO_NAME.git"
  git push -u origin main --force
fi

echo "Esperando inicio de GitHub Actions..."
sleep 6
RUN_ID=$(gh run list --limit 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN_ID" --exit-status

echo "=== 7. Descargando APK, JAR y JAD en /sdcard/Download ==="
rm -rf /tmp/soltia_artifacts "$HOME/soltia_artifacts"
mkdir -p "$HOME/soltia_artifacts"
gh run download "$RUN_ID" -D "$HOME/soltia_artifacts"

cp "$HOME/soltia_artifacts/WindOfSoltia-APK/app-debug.apk" "$OUT_DIR/WindOfSoltia-v1.0.apk"
cp "$HOME/soltia_artifacts/WindOfSoltia-J2ME/WindOfSoltia-v1.0.jar" "$OUT_DIR/WindOfSoltia-v1.0.jar"
cp "$HOME/soltia_artifacts/WindOfSoltia-J2ME/WindOfSoltia-v1.0.jad" "$OUT_DIR/WindOfSoltia-v1.0.jad"

echo "=== ARCHIVOS LISTOS EN /sdcard/Download ==="
ls -lh "$OUT_DIR/WindOfSoltia-v1.0."*
