import json
import os
import shutil
import subprocess
import time

OUT = "/sdcard/Download/benchtwin_play/dron_ia_asistente"
os.makedirs(OUT, exist_ok=True)

def simular_escenario(nombre, mah, voltaje_v, corriente_a, peso_g, reserva_pct=25.0):
    ah = mah / 1000.0
    wh_total = ah * voltaje_v
    wh_util = wh_total * max(0.0, min(1.0, (100.0 - reserva_pct) / 100.0))
    potencia_w = voltaje_v * corriente_a
    minutos = (wh_util / potencia_w) * 60.0
    return {
        "escenario": nombre,
        "peso_total_g": peso_g,
        "capacidad_mah": mah,
        "voltaje_v": voltaje_v,
        "corriente_media_a": corriente_a,
        "reserva_pct": reserva_pct,
        "wh_total": round(wh_total, 2),
        "wh_util": round(wh_util, 2),
        "potencia_w": round(potencia_w, 2),
        "minutos_estimados": round(minutos, 1)
    }

escenarios = [
    simular_escenario("LiPo 3S equilibrado (meta 15 min)", mah=4500, voltaje_v=11.1, corriente_a=15.0, peso_g=950, reserva_pct=25.0),
    simular_escenario("4 celdas tipo telefono en paralelo (4P)", mah=32000, voltaje_v=3.7, corriente_a=28.0, peso_g=1650, reserva_pct=25.0)
]

reporte = {
    "ts": round(time.time(), 2),
    "hardware": "ESP32-S3 (N16R8), SSD1306, INMP441, MAX98357A, PTT GPIO 0, enlace 5G",
    "escenarios": escenarios
}

out_file = f"{OUT}/pruebas_autonomia.json"
with open(out_file, "w", encoding="utf-8") as f:
    json.dump(reporte, f, indent=2, ensure_ascii=False)

print(json.dumps(reporte, indent=2, ensure_ascii=False))
print("Guardado en:", out_file)

mp3_path = f"{OUT}/prueba_autonomia.mp3"
if shutil.which("edge-tts"):
    subprocess.run([
        "edge-tts",
        "--voice", "es-CO-GonzaloNeural",
        "--text", "Pruebas de autonomia guardadas en la carpeta del proyecto",
        "--write-media", mp3_path
    ], check=False)
    if os.path.exists(mp3_path) and os.path.getsize(mp3_path) > 0 and shutil.which("mpv"):
        subprocess.run(["mpv", "--no-video", mp3_path], check=False)
