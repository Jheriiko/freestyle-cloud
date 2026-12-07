import os, shutil
from playwright.sync_api import sync_playwright

os.environ.setdefault("PLAYWRIGHT_NODEJS_PATH", shutil.which("node") or "/data/data/com.termux/files/usr/bin/node")
os.environ.setdefault("PLAYWRIGHT_BROWSERS_PATH", os.path.expanduser("~/.cache/ms-playwright"))

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
EXE = "/data/data/com.termux/files/usr/bin/chromium-browser"

# 1. Plantilla base de firmware para ESP32-S3 + OLED I2C + I2S (INMP441 / MAX98357A)
sketch_ino = """#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <driver/i2s.h>

#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 64
#define OLED_ADDR 0x3C

// Bus I2C (OLED SSD1306) en ESP32-S3
#define I2C_SDA 8
#define I2C_SCL 9

// Bus I2S Mic INMP441
#define MIC_WS   4
#define MIC_SCK  5
#define MIC_SD   6
#define I2S_MIC_PORT I2S_NUM_0

// Bus I2S Amp MAX98357A
#define AMP_LRC  7
#define AMP_BCLK 15
#define AMP_DIN  16
#define I2S_AMP_PORT I2S_NUM_1

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, -1);

void setup() {
  Serial.begin(115200);
  Wire.begin(I2C_SDA, I2C_SCL);

  if (!display.begin(SSD1306_SWITCHCAPVCC, OLED_ADDR)) {
    Serial.println("Fallo al iniciar OLED SSD1306");
  } else {
    display.clearDisplay();
    display.setTextSize(1);
    display.setTextColor(SSD1306_WHITE);
    display.setCursor(0, 0);
    display.println("ESP32-S3 LISTO");
    display.println("OLED + I2S OK");
    display.display();
  }
}

void loop() {
  // Logica de captura I2S, consulta API y reproduccion por MAX98357A
  delay(500);
}
"""
with open(f"{OUT}/asistente_esp32_s3_base.ino", "w", encoding="utf-8") as f:
    f.write(sketch_ino.strip() + "\n")

with sync_playwright() as p:
    browser = p.chromium.launch(
        executable_path=EXE,
        headless=True,
        args=[
            "--no-sandbox",
            "--disable-dev-shm-usage",
            "--use-gl=angle",
            "--use-angle=swiftshader",
            "--enable-webgl",
            "--ignore-gpu-blocklist",
            "--disable-blink-features=AutomationControlled",
        ],
    )
    context = browser.new_context(
        viewport={"width": 412, "height": 915},
        user_agent="Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36",
    )
    page = context.new_page()
    page.goto("https://benchtwin.com/#/", wait_until="domcontentloaded", timeout=60000)
    page.wait_for_timeout(8000)

    # Cambiar a pestana ELECTRONICS si esta visible
    for sel in ["text=ELECTRONICS", "button:has-text('ELECTRONICS')", "[role='tab']:has-text('ELECTRONICS')"]:
        loc = page.locator(sel).first
        if loc.count() > 0 and loc.is_visible():
            loc.click()
            page.wait_for_timeout(2000)
            print("Pestana activa:", sel)
            break

    # Buscar ESP32 en cualquier input visible
    inputs = page.locator("input:visible")
    if inputs.count() > 0:
        inputs.first.fill("ESP32")
        inputs.first.press("Enter")
        page.wait_for_timeout(2500)
        print("Filtro ESP32 enviado.")

    # Listar elementos visibles tras filtrar
    items = page.evaluate("""() => {
        return Array.from(document.querySelectorAll('button, [role="button"], div, span'))
            .map(e => (e.innerText || '').trim())
            .filter(t => t.length > 1 && t.length < 35 && /esp|oled|servo|led|sensor|box|plate/i.test(t));
    }""")
    print("Coincidencias visibles:", list(dict.fromkeys(items))[:25])

    page.screenshot(path=f"{OUT}/06_electronics_esp32.png")
    browser.close()

print("Generados en:", OUT)
