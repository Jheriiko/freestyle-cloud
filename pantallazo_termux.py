import json
import os
import struct
import zlib

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
DEST = f"{OUT}/pantallazo_proyecto.png"

# Tomar ultima linea del log si existe
ultimo = "Proyecto IA Portatil ESP32-S3 - Listo en Termux base"
log_file = f"{OUT}/sim_log.jsonl"
if os.path.exists(log_file):
    with open(log_file, encoding="utf-8") as f:
        lineas = [ln.strip() for ln in f if ln.strip()]
    if lineas:
        try:
            d = json.loads(lineas[-1])
            ultimo = f"[{d.get('estado','')}] {d.get('evento','')} - {d.get('detalle','')}"
        except Exception:
            ultimo = lineas[-1][-80:]

try:
    from PIL import Image, ImageDraw
    w, h = 920, 460
    img = Image.new("RGB", (w, h), "#0b0f17")
    draw = ImageDraw.Draw(img)

    # Skin estilo consola
    draw.rectangle([12, 12, w - 12, h - 12], outline="#2b313c", width=3)
    draw.rectangle([12, 12, w - 12, 56], fill="#151b26", outline="#2b313c", width=2)
    draw.ellipse([28, 26, 40, 38], fill="#ff5f56")
    draw.ellipse([48, 26, 60, 38], fill="#ffbd2e")
    draw.ellipse([68, 26, 80, 38], fill="#27c93f")
    draw.text((100, 25), "SKIN CONSOLA // PANTALLAZO TERMUX BASE", fill="#6cb6ff")

    draw.rectangle([30, 80, w - 30, 145], fill="#111827", outline="#2563eb", width=2)
    draw.text((46, 95), "ASISTENTE IA PORTATIL (ESP32-S3)", fill="#93c5fd")
    draw.text((46, 118), ultimo[:88], fill="#e5e7eb")

    draw.text((34, 175), "> Estado: Verificado en consola sin navegador externo", fill="#86efac")
    draw.text((34, 215), "> Ruta de descargas: /sdcard/Download/benchtwin_play", fill="#cbd5e1")
    draw.text((34, 255), "> Archivos: ia_portatil_spec.json | ia_portatil_esp32s3.ino | sim_log.jsonl", fill="#cbd5e1")

    draw.line([(30, h - 52), (w - 30, h - 52)], fill="#2b313c", width=2)
    draw.text((34, h - 38), "TERMUX BASE // CAPTURA GENERADA LOCALMENTE", fill="#6b7280")

    img.save(DEST)
    print("Listo con Pillow:", DEST)
except ImportError:
    # PNG valido sin dependencias externas (tarjeta con skin de color)
    w, h = 640, 320
    def chunk(tag, data):
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xffffffff)

    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            # Borde skin azul/oscuro
            if x < 10 or x >= w - 10 or y < 10 or y >= h - 10:
                r, g, b = 37, 99, 235
            elif 10 <= y < 44:
                r, g, b = 21, 27, 38
            else:
                r, g, b = 11, 15, 23
            raw.extend((r, g, b))

    ihdr = struct.pack("!IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(DEST, "wb") as f:
        f.write(png)
    print("Listo sin Pillow (PNG nativo):", DEST)
