import json
import os
import time

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
LOG_PATH = f"{OUT}/sim_log.jsonl"

PINES = {
    "oled_sda": 8,
    "oled_scl": 9,
    "mic_ws": 4,
    "mic_sck": 5,
    "mic_sd": 6,
    "amp_lrc": 7,
    "amp_bclk": 15,
    "amp_din": 16,
    "btn_ptt": 0,
}

def validar_pines(pines):
    usados = list(pines.values())
    duplicados = [p for p in set(usados) if usados.count(p) > 1]
    return len(duplicados) == 0, duplicados

def registrar(evento, estado, detalle):
    entry = {
        "ts": round(time.time(), 2),
        "evento": evento,
        "estado": estado,
        "detalle": detalle,
    }
    with open(LOG_PATH, "a", encoding="utf-8") as f:
        f.write(json.dumps(entry, ensure_ascii=False) + "\n")
    print(f"[{estado}] {evento}: {detalle}", flush=True)

ok, dup = validar_pines(PINES)
if not ok:
    registrar("ERROR_PINES", "SIN_RED", f"GPIO duplicados: {dup}")
    raise SystemExit(1)

registrar("BOOT", "LISTO", f"Pines validados ({len(PINES)} señales)")
registrar("PTT_DOWN", "ESCUCHANDO", f"Capturando I2S WS={PINES['mic_ws']} SCK={PINES['mic_sck']} SD={PINES['mic_sd']}")
time.sleep(0.5)
registrar("PTT_UP", "PENSANDO", "Audio enviado a motor/API para respuesta")
time.sleep(0.5)
registrar("TTS_READY", "HABLANDO", f"Reproduciendo I2S LRC={PINES['amp_lrc']} BCLK={PINES['amp_bclk']} DIN={PINES['amp_din']}")
time.sleep(0.5)
registrar("DONE", "LISTO", "Ciclo completo; en espera")
