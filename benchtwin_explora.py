import os, shutil
os.environ.setdefault("PLAYWRIGHT_NODEJS_PATH", shutil.which("node") or "/data/data/com.termux/files/usr/bin/node")
import os
from playwright.sync_api import sync_playwright

OUT = "/sdcard/Download/benchtwin_play"
os.makedirs(OUT, exist_ok=True)
EXE = "/data/data/com.termux/files/usr/bin/chromium-browser"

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
        ],
    )
    page = browser.new_page(viewport={"width": 412, "height": 915})
    page.goto("https://benchtwin.com/#/", wait_until="domcontentloaded", timeout=60000)
    page.wait_for_timeout(7000)

    page.screenshot(path=f"{OUT}/01_cargado.png")
    print("URL:", page.url)

    textos = page.evaluate("""() => {
        const els = Array.from(document.querySelectorAll('button, [role="button"], a'));
        return els
            .map(e => (e.innerText || e.getAttribute('aria-label') || '').trim())
            .filter(t => t.length > 0 && t.length < 40);
    }""")
    print("Controles detectados:", textos[:30])

    for sel in ["button:has-text('Piezas')", "text=Piezas", "[aria-label*='Piezas' i]"]:
        loc = page.locator(sel).first
        if loc.count() > 0 and loc.is_visible():
            loc.click()
            page.wait_for_timeout(2500)
            page.screenshot(path=f"{OUT}/02_panel_piezas.png")
            print("Click en Piezas con:", sel)
            break

    inputs = page.locator("input:visible")
    if inputs.count() > 0:
        inputs.first.fill("ESP32")
        inputs.first.press("Enter")
        page.wait_for_timeout(2500)
        page.screenshot(path=f"{OUT}/03_buscar_esp32.png")
        print("Escribio ESP32 en el buscador visible.")

    browser.close()
    print("Capturas en:", OUT)
