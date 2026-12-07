import os
import struct
import zlib

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)

ETAPAS = [
    (
        "guia_01_energia_y_boton.png",
        "GUIA CAMPO 1/4 // ENERGIA Y BOTON PTT",
        "PRUEBA INICIAL DE ALIMENTACION Y GPIO 0",
        [
            "1. Revisar 3.3V y GND comun sin cortos en el ESP32-S3.",
            "2. Conectar pulsador entre GPIO 0 y GND (INPUT_PULLUP).",
            "3. Confirmar lectura limpia al pulsar y soltar antes de sumar modulos.",
        ],
    ),
    (
        "guia_02_pantalla_oled.png",
        "GUIA CAMPO 2/4 // OLED SSD1306 I2C",
        "VISUALIZACION DE ESTADOS EN CAMPO",
        [
            "1. Cablear SDA -> GPIO 8 y SCL -> GPIO 9 (direccion 0x3C).",
            "2. Alimentar con 3.3V y GND.",
            "3. Mostrar estados cortos: LISTO, ESCUCHANDO, PENSANDO, HABLANDO.",
        ],
    ),
    (
        "guia_03_audio_i2s.png",
        "GUIA CAMPO 3/4 // MIC INMP441 Y AMP MAX98357A",
        "CAPTURA Y SALIDA DE AUDIO SEPARADAS",
        [
            "1. INMP441: WS->GPIO 4, SCK->GPIO 5, SD->GPIO 6, SEL->GND.",
            "2. MAX98357A: LRC->GPIO 7, BCLK->GPIO 15, DIN->GPIO 16.",
            "3. Probar entrada y salida por separado antes de enlazar la respuesta.",
        ],
    ),
    (
        "guia_04_operacion_y_fallos.png",
        "GUIA CAMPO 4/4 // OPERACION Y RESPALDO",
        "CONTINUIDAD CUANDO FALLA RED O PULSO",
        [
            "1. Si el pulso es muy corto (< 0.3s), descartar y volver a LISTO.",
            "2. Si hay fallo de red o timeout, pasar a SIN_RED y avisar en OLED.",
            "3. Recuperar a LISTO al volver la conexion y registrar el evento.",
        ],
    ),
]

def write_png(path, w=640, h=300, border=(37, 99, 235)):
    def chunk(tag, data):
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xffffffff)
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            if x < 10 or x >= w - 10 or y < 10 or y >= h - 10:
                r, g, b = border
            elif 10 <= y < 42:
                r, g, b = 21, 27, 38
            else:
                r, g, b = 11, 15, 23
            raw.extend((r, g, b))
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

try:
    from PIL import Image, ImageDraw
    for fname, titulo, subtitulo, lineas in ETAPAS:
        w, h = 940, 460
        img = Image.new("RGB", (w, h), "#0b0f17")
        draw = ImageDraw.Draw(img)
        draw.rectangle([12, 12, w - 12, h - 12], outline="#2b313c", width=3)
        draw.rectangle([12, 12, w - 12, 58], fill="#151b26", outline="#2b313c", width=2)
        draw.text((32, 26), titulo, fill="#6cb6ff")
        draw.rectangle([30, 76, w - 30, 122], fill="#111827", outline="#2563eb", width=2)
        draw.text((46, 92), subtitulo, fill="#93c5fd")
        y = 148
        for ln in lineas:
            draw.text((40, y), ln, fill="#e5e7eb")
            y += 54
        draw.line([(30, h - 50), (w - 30, h - 50)], fill="#2b313c", width=2)
        draw.text((36, h - 36), f"ARCHIVO: {OUT}/{fname}", fill="#86efac")
        img.save(f"{OUT}/{fname}")
        print("Generado:", f"{OUT}/{fname}")
except ImportError:
    for fname, _, _, _ in ETAPAS:
        p = f"{OUT}/{fname}"
        write_png(p)
        print("Generado (sin Pillow):", p)
