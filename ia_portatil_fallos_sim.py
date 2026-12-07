import json
import os
import time

OUT = "/sdcard/Download/benchtwin_play"
LOG_PATH = f"{OUT}/sim_log.jsonl"
RESUMEN_PATH = f"{OUT}/resumen_sesion.txt"

def log_event(evento, estado, detalle, ok=True):
    item = {
        "ts": round(time.time(), 2),
        "evento": evento,
        "estado": estado,
        "ok": ok,
        "detalle": detalle,
    }
    with open(LOG_PATH, "a", encoding="utf-8") as f:
        f.write(json.dumps(item, ensure_ascii=False) + "\n")
    marca = "OK" if ok else "FALLO"
    print(f"[{estado}] ({marca}) {evento}: {detalle}", flush=True)

# Escenario 1: Corto de voz muy breve (< 0.3s) -> cancelar sin llamar API
log_event("PTT_DOWN", "ESCUCHANDO", "Pulso corto detectado")
time.sleep(0.15)
log_event("PTT_UP_CORTO", "LISTO", "Audio demasiado corto; descartado sin gasto de red", ok=True)

# Escenario 2: Error de red / timeout en consulta -> entrar a SIN_RED y reintentar
log_event("PTT_DOWN", "ESCUCHANDO", "Capturando consulta de trabajo")
time.sleep(0.2)
log_event("API_TIMEOUT", "SIN_RED", "Sin respuesta de red/API; mostrando aviso en OLED", ok=False)
time.sleep(0.3)
log_event("NET_RECOVER", "LISTO", "Conexion restablecida; listo para reintentar", ok=True)

# Generar reporte legible de todos los eventos acumulados
lineas = []
with open(LOG_PATH, encoding="utf-8") as f:
    for raw in f:
        ev = json.loads(raw)
        lineas.append(f"{ev['ts']} | {ev['estado']:10s} | ok={str(ev.get('ok', True)):5s} | {ev['evento']} -> {ev['detalle']}")

with open(RESUMEN_PATH, "w", encoding="utf-8") as f:
    f.write("\n".join(lineas) + "\n")

print("\n--- RESUMEN GUARDADO EN:", RESUMEN_PATH)
print("\n".join(lineas[-6:]))
