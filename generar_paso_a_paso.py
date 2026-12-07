import os
import struct
import zlib

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)

PASOS = [
    (
        "01_armar_base_mcu.png",
        "ARMADO 1/3 // ESP32-S3 + BOTON PTT",
        "BASE Y CONTROL MANUAL",
        [
            "1. Montar ESP32-S3 (N16R8) en protoboard o soporte.",
            "2. Conectar boton PTT a GPIO 0 (INPUT_PULLUP a GND).",
            "3. Verificar alimentacion estable de 3.3V y GND comun.",
        ],
    ),
    (
        "02_armar_pantalla_oled.png",
        "ARMADO 2/3 // PANTALLA OLED SSD1306 (I2C)",
        "INDICADOR VISUAL DE ESTADOS",
        [
            "1. Conectar SDA -> GPIO 8 y SCL -> GPIO 9 (direccion 0x3C).",
            "2. Alimentar con 3.3V y GND.",
            "3. Probar textos cortos: LISTO, ESCUCHANDO, PENSANDO, HABLANDO.",
        ],
    ),
    (
        "03_armar_audio_i2s.png",
        "ARMADO 3/3 // MICROFONO INMP441 + AMP MAX98357A",
        "ENTRADA Y SALIDA DE VOZ I2S",
        [
            "1. Mic INMP441: WS->GPIO 4, SCK->GPIO 5, SD->GPIO 6, SEL->GND.",
            "2. Amp MAX98357A: LRC->GPIO 7, BCLK->GPIO 15, DIN->GPIO 16.",
            "3. Probar captura y reproduccion por separado antes de enlazar API.",
        ],
    ),
    (
        "04_mando_ciclo_normal.png",
        "AL MANDO 1/2 // OPERACION NORMAL",
        "FLUJO DE USO DIARIO",
        [
            "1. Mantener GPIO 0 pulsado -> estado ESCUCHANDO (graba I2S).",
            "2. Soltar GPIO 0 -> estado PENSANDO (envia consulta).",
            "3. Recibir respuesta -> estado HABLANDO (salida MAX98357A) y vuelve a LISTO.",
        ],
    ),
    (
        "05_mando_fallos_y_recuperacion.png",
        "AL MANDO 2/2 // MANEJO DE FALLOS",
        "RESPALDO Y CONTINUIDAD",
        [
            "1. Pulso muy corto (< 0.3s): descarta captura y vuelve a LISTO sin gasto.",
            "2. Sin red o timeout de API: pasa a SIN_RED y avisa en OLED.",
            "3. Al volver la conexion: recupera a LISTO listo para reintentar.",
        ],
    ),
]

def save_png_fallback(path, w=640, h=300, accent=(37, 99, 235)):
    def chunk(tag, data):
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xffffffff)
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            if x < 10 or x >= w - 10 or y < 10 or y >= h - 10:
                r, g, b = accent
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
    for fname, titulo, subtitulo, pasos in PASOS:
        w, h = 940, 480
        img = Image.new("RGB", (w, h), "#0b0f17")
        draw = ImageDraw.Draw(img)

        draw.rectangle([12, 12, w - 12, h - 12], outline="#2b313c", width=3)
        draw.rectangle([12, 12, w - 12, 58], fill="#151b26", outline="#2b313c", width=2)
        draw.ellipse([28, 27, 40, 39], fill="#ff5f56")
        draw.ellipse([48, 27, 60, 39], fill="#ffbd2e")
        draw.ellipse([68, 27, 80, 39], fill="#27c93f")
        draw.text((98, 26), titulo, fill="#6cb6ff")

        draw.rectangle([30, 78, w - 30, 124], fill="#111827", outline="#2563eb", width=2)
        draw.text((46, 94), subtitulo, fill="#93c5fd")

        y = 152
        for p in pasos:
            draw.text((40, y), p, fill="#e5e7eb")
            y += 56

        draw.line([(30, h - 52), (w - 30, h - 52)], fill="#2b313c", width=2)
        draw.text((36, h - 38), f"GUARDADO EN: {OUT}/{fname}", fill="#86efac")

        out_path = f"{OUT}/{fname}"
        img.save(out_path)
        print("Creado:", out_path)
except ImportError:
    for fname, _, _, _ in PASOS:
        out_path = f"{OUT}/{fname}"
        save_png_fallback(out_path)
        print("Creado (sin Pillow):", out_path)
