import json, os, shutil
from playwright.sync_api import sync_playwright

os.environ.setdefault("PLAYWRIGHT_NODEJS_PATH", shutil.which("node") or "/data/data/com.termux/files/usr/bin/node")
os.environ.setdefault("PLAYWRIGHT_BROWSERS_PATH", os.path.expanduser("~/.cache/ms-playwright"))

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

    inputs = page.locator("input:visible")
    if inputs.count() > 0:
        inputs.first.fill("ESP32")
        inputs.first.press("Enter")
        page.wait_for_timeout(2500)

    info = page.evaluate("""() => {
        const matches = [];
        for (const el of document.querySelectorAll("*")) {
            const txt = (el.innerText || "").trim();
            if (!txt || txt.length > 80) continue;
            if (/esp32/i.test(txt)) {
                const r = el.getBoundingClientRect();
                matches.push({
                    tag: el.tagName,
                    text: txt.replace(/\\s+/g, " "),
                    x: Math.round(r.x),
                    y: Math.round(r.y),
                    w: Math.round(r.width),
                    h: Math.round(r.height),
                });
            }
        }
        return matches.slice(0, 20);
    }""")

    print("Nodos con ESP32:", json.dumps(info, ensure_ascii=False, indent=2))

    # Probar clic en el primer nodo visible con ESP32 y ver si cambia el texto o navegador de elementos
    esp_loc = page.locator("text=/ESP32/i").first
    if esp_loc.count() > 0:
        esp_loc.scroll_into_view_if_needed()
        esp_loc.click(force=True)
        page.wait_for_timeout(2500)

    page.screenshot(path=f"{OUT}/08_debug_esp32.png")
    cuerpo = page.inner_text("body") if page.locator("body").count() else ""
    for line in cuerpo.splitlines():
        if any(k in line.lower() for k in ["element", "elementos", "esp32", "navegador", "parts"]):
            print("LINEA:", line.strip())

    browser.close()
