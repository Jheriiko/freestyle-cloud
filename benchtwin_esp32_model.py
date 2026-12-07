import os, shutil
from playwright.sync_api import sync_playwright

os.environ.setdefault("PLAYWRIGHT_NODEJS_PATH", shutil.which("node") or "/data/data/com.termux/files/usr/bin/node")
os.environ.setdefault("PLAYWRIGHT_BROWSERS_PATH", os.path.expanduser("~/.cache/ms-playwright"))

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
EXE = "/data/data/com.termux/files/usr/bin/chromium-browser"

# 1. Guardar referencia estructurada del montaje ESP32 para Benchtwin / prototipo
modelo_txt = """PROYECTO BASE ESP32 (MODELADO & SIMULACION)
Placa: ESP32 DevKit / ESP32-S3
Bus I2C (OLED SSD1306 128x64):
  - SDA -> GPIO 21 (ESP32 clasico) / GPIO 8 (ESP32-S3 habitual)
  - SCL -> GPIO 22 (ESP32 clasico) / GPIO 9 (ESP32-S3 habitual)
  - VCC -> 3.3V
  - GND -> GND

Entradas / Salidas de prueba:
  - Boton / Pulsador -> GPIO 4 (INPUT_PULLUP a GND)
  - LED / Actuador prueba -> GPIO 2 o GPIO 5 (con resistencia 220-330 ohm)
"""
with open(f"{OUT}/modelo_esp32_pines.txt", "w", encoding="utf-8") as f:
    f.write(modelo_txt.strip() + "\n")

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

    page.screenshot(path=f"{OUT}/04_estado_inicial.png")
    cuerpo = page.inner_text("body") if page.locator("body").count() else ""
    print("URL:", page.url)
    print("Texto visible (resumen):", " | ".join(cuerpo.split())[:220])

    # Intentar cerrar o avanzar si hay boton Privacy / Aceptar
    for sel in ["button:has-text('Accept')", "button:has-text('Aceptar')", "button:has-text('Agree')", "button:has-text('Continue')"]:
        loc = page.locator(sel).first
        if loc.count() > 0 and loc.is_visible():
            loc.click()
            page.wait_for_timeout(3000)
            print("Click en:", sel)
            break

    # Intentar abrir Piezas y buscar ESP32 si ya cargo el editor
    for sel in ["button:has-text('Piezas')", "text=Piezas", "[aria-label*='Piezas' i]"]:
        loc = page.locator(sel).first
        if loc.count() > 0 and loc.is_visible():
            loc.click()
            page.wait_for_timeout(2500)
            inputs = page.locator("input:visible")
            if inputs.count() > 0:
                inputs.first.fill("ESP32")
                inputs.first.press("Enter")
                page.wait_for_timeout(2500)
                print("Busco ESP32 en Piezas.")
            break

    page.screenshot(path=f"{OUT}/05_tras_interaccion.png")
    browser.close()

print("Archivos en:", OUT)
