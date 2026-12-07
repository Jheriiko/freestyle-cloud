import json
import os
import time

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
LOG_FILE = f"{OUT}/flujo_portatil.jsonl"

MODOS = ["VOZ_RAPIDA", "NOTA_CAMPO", "ESTADO_SISTEMA"]

def paso(modo, estado, accion, resultado):
    registro = {
        "ts": round(time.time(), 2),
        "modo": modo,
        "estado": estado,
        "accion": accion,
        "resultado": resultado,
    }
    with open(LOG_FILE, "a", encoding="utf-8") as f:
        f.write(json.dumps(registro, ensure_ascii=False) + "\n")
    print(f"[{estado} | {modo}] {accion} -> {resultado}", flush=True)

def ejecutar_flujo(modo="VOZ_RAPIDA", orden_simulada="Revisar estado y pendientes del dia"):
    if modo not in MODOS:
        modo = "VOZ_RAPIDA"

    paso(modo, "LISTO", "Espera en GPIO 0", "OLED listo (SDA=8, SCL=9)")
    paso(modo, "ESCUCHANDO", "Mic INMP441 activo (I2S)", f"Orden capturada: '{orden_simulada}'")
    time.sleep(0.3)

    if modo == "NOTA_CAMPO":
        respuesta = f"Nota registrada: {orden_simulada}"
    elif modo == "ESTADO_SISTEMA":
        respuesta = "ESP32-S3 OK | I2C/I2S asignados | Log activo"
    else:
        respuesta = f"Respuesta lista para: {orden_simulada}"

    paso(modo, "PENSANDO", "Procesando flujo local/remoto", "Respuesta generada")
    time.sleep(0.3)
    paso(modo, "HABLANDO", "Amp MAX98357A (I2S)", respuesta)
    time.sleep(0.3)
    paso(modo, "LISTO", "Retorno a espera", "Ciclo completado")

if __name__ == "__main__":
    ejecutar_flujo("VOZ_RAPIDA", "Confirmar agenda y pendientes de hoy")
    ejecutar_flujo("NOTA_CAMPO", "Recordar revisar repuestos y materiales")
    print("Guardado en:", LOG_FILE)
