import json
import os
import shutil
import subprocess

OUT = "/sdcard/Download/benchtwin_play"
FLUJO_LOG = f"{OUT}/flujo_portatil.jsonl"
SIM_LOG = f"{OUT}/sim_log.jsonl"

def obtener_ultima_respuesta():
    for path in (FLUJO_LOG, SIM_LOG):
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                lineas = [ln.strip() for ln in f if ln.strip()]
            for ln in reversed(lineas):
                try:
                    d = json.loads(ln)
                    if d.get("estado") == "HABLANDO" and d.get("resultado"):
                        return d["resultado"]
                except Exception:
                    pass
            if lineas:
                try:
                    d = json.loads(lineas[-1])
                    return d.get("detalle") or d.get("resultado") or "Asistente listo"
                except Exception:
                    return lineas[-1][-90:]
    return "Asistente portatil ESP32 listo en Termux base"

def hablar(texto):
    print(f"[HABLANDO] {texto}", flush=True)
    if shutil.which("termux-tts-speak"):
        subprocess.run(["termux-tts-speak", texto], check=False)
    elif shutil.which("edge-tts"):
        mp3_out = f"{OUT}/respuesta_voz.mp3"
        subprocess.run(["edge-tts", "--text", texto, "--write-media", mp3_out], check=False)
        if os.path.exists(mp3_out) and shutil.which("mpv"):
            subprocess.run(["mpv", "--no-video", mp3_out], check=False)
    else:
        print("[Aviso] Instala termux-api (termux-tts-speak) o edge-tts si quieres audio por parlante.", flush=True)

if __name__ == "__main__":
    msg = obtener_ultima_respuesta()
    hablar(msg)
