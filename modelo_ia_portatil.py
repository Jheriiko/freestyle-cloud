import http.server
import json
import os
import shutil
import socketserver
import subprocess
import threading
import time

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
PORT = 8765

# 1. Guardar mapa de pines y estados del asistente portatil ESP32-S3
especificacion = {
    "proyecto": "Asistente IA Portatil ESP32-S3",
    "mcu": "ESP32-S3 (N16R8)",
    "pines": {
        "oled_ssd1306_i2c": {"sda": 8, "scl": 9, "addr": "0x3C", "vcc": "3.3V"},
        "mic_inmp441_i2s": {"ws": 4, "sck": 5, "sd": 6, "sel": "GND (canal izquierdo)"},
        "amp_max98357a_i2s": {"lrc": 7, "bclk": 15, "din": 16, "sd_mode": "3.3V o GPIO"},
        "boton_ptt": {"gpio": 0, "modo": "INPUT_PULLUP (activo en LOW)"}
    },
    "estados_ui": ["LISTO", "ESCUCHANDO", "PENSANDO", "HABLANDO", "SIN_RED"]
}

with open(f"{OUT}/ia_portatil_spec.json", "w", encoding="utf-8") as f:
    json.dump(especificacion, f, ensure_ascii=False, indent=2)

# 2. Guardar firmware base con maquina de estados para el asistente portatil
firmware_ino = """#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <driver/i2s.h>

#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 64
#define OLED_ADDR 0x3C

#define I2C_SDA 8
#define I2C_SCL 9

#define MIC_WS   4
#define MIC_SCK  5
#define MIC_SD   6

#define AMP_LRC  7
#define AMP_BCLK 15
#define AMP_DIN  16

#define BTN_PTT  0

enum EstadoAsistente {
  ESTADO_LISTO,
  ESTADO_ESCUCHANDO,
  ESTADO_PENSANDO,
  ESTADO_HABLANDO,
  ESTADO_SIN_RED
};

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, -1);
EstadoAsistente estadoActual = ESTADO_LISTO;

const char* textoEstado(EstadoAsistente e) {
  switch (e) {
    case ESTADO_ESCUCHANDO: return "ESCUCHANDO...";
    case ESTADO_PENSANDO:   return "PENSANDO...";
    case ESTADO_HABLANDO:   return "HABLANDO";
    case ESTADO_SIN_RED:    return "SIN RED / API";
    default:                return "IA PORTATIL OK";
  }
}

void mostrarPantalla(const char* subtitulo) {
  display.clearDisplay();
  display.setTextSize(1);
  display.setTextColor(SSD1306_WHITE);
  display.setCursor(0, 2);
  display.println(textoEstado(estadoActual));
  display.drawLine(0, 14, 127, 14, SSD1306_WHITE);
  display.setCursor(0, 22);
  display.println(subtitulo);
  display.display();
}

void setup() {
  Serial.begin(115200);
  pinMode(BTN_PTT, INPUT_PULLUP);
  Wire.begin(I2C_SDA, I2C_SCL);

  if (!display.begin(SSD1306_SWITCHCAPVCC, OLED_ADDR)) {
    Serial.println("OLED no detectada");
  }
  mostrarPantalla("Mantener GPIO0: hablar");
}

void loop() {
  bool botonPresionado = (digitalRead(BTN_PTT) == LOW);

  if (botonPresionado && estadoActual != ESTADO_ESCUCHANDO) {
    estadoActual = ESTADO_ESCUCHANDO;
    mostrarPantalla("Grabando audio I2S...");
    Serial.println("[EVENTO] Iniciar captura INMP441");
  } else if (!botonPresionado && estadoActual == ESTADO_ESCUCHANDO) {
    estadoActual = ESTADO_PENSANDO;
    mostrarPantalla("Enviando consulta...");
    Serial.println("[EVENTO] Procesar audio/texto");
    delay(800);
    estadoActual = ESTADO_HABLANDO;
    mostrarPantalla("Salida MAX98357A");
    Serial.println("[EVENTO] Reproducir respuesta");
    delay(800);
    estadoActual = ESTADO_LISTO;
    mostrarPantalla("Listo para otra orden");
  }

  delay(50);
}
"""

with open(f"{OUT}/ia_portatil_esp32s3.ino", "w", encoding="utf-8") as f:
    f.write(firmware_ino.strip() + "\n")

class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/" or self.path.startswith("/index"):
            html = f"""<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Asistente IA Portatil - Modelo</title>
  <style>
    body {{ margin: 0; background: #111; color: #eee; font-family: monospace; padding: 12px; }}
    pre {{ background: #1a1a1a; border: 1px solid #333; padding: 10px; overflow-x: auto; font-size: 12px; }}
    h3 {{ margin: 12px 0 6px; color: #7cd4ff; }}
  </style>
</head>
<body>
  <h2>Modelo Asistente IA Portatil (ESP32-S3)</h2>
  <p>Archivos guardados en <code>/sdcard/Download/benchtwin_play</code></p>
  <h3>Especificacion de Pines y Estados</h3>
  <pre>{json.dumps(especificacion, ensure_ascii=False, indent=2)}</pre>
  <h3>Firmware Base (.ino)</h3>
  <pre>{firmware_ino.strip()}</pre>
</body>
</html>"""
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(html.encode("utf-8"))
            return
        self.send_response(404)
        self.end_headers()

    def log_message(self, format, *args):
        return

def serve():
    with socketserver.TCPServer(("127.0.0.1", PORT), Handler) as httpd:
        httpd.serve_forever()

threading.Thread(target=serve, daemon=True).start()
url = f"http://127.0.0.1:{PORT}"
print("Generados:", f"{OUT}/ia_portatil_spec.json", "y", f"{OUT}/ia_portatil_esp32s3.ino")
print("Abriendo en navegador:", url)
if shutil.which("termux-open-url"):
    subprocess.run(["termux-open-url", url], check=False)

try:
    while True:
        time.sleep(5)
except KeyboardInterrupt:
    print("\nServidor detenido.")
