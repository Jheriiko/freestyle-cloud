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
        viewport={"width": 1280, "height": 800},
        user_agent="Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36",
    )
    page = context.new_page()
    page.goto("https://benchtwin.com/#/", wait_until="domcontentloaded", timeout=60000)
    page.wait_for_timeout(8000)

    # Activar pestana ELECTRONICS si existe
    elec = page.locator("button:has-text('ELECTRONICS')").or_(page.get_by_text("ELECTRONICS", exact=False)).first
    if elec.count() > 0 and elec.is_visible():
        elec.click()
        page.wait_for_timeout(1500)
        print("Click en ELECTRONICS")

    # Buscar input de piezas visible dentro del viewport
    search_box = page.locator("input[placeholder*='Search parts' i]").or_(page.locator("input[type='search']")).first
    if search_box.count() > 0 and search_box.is_visible():
        search_box.click()
        search_box.fill("ESP32")
        page.wait_for_timeout(2500)
        print("Escribio ESP32 en Search parts")

    visibles_esp = page.evaluate("""() => {
        const out = [];
        for (const el of document.querySelectorAll("button, [role='button'], div, span, li")) {
            const r = el.getBoundingClientRect();
            if (r.width <= 10 || r.height <= 10) continue;
            if (r.x < 0 || r.y < 0 || r.x > window.innerWidth || r.y > window.innerHeight) continue;
            const txt = (el.innerText || "").trim().replace(/\\s+/g, " ");
            if (!txt || txt.length > 80) continue;
            if (/esp32/i.test(txt)) {
                out.push({
                    tag: el.tagName,
                    text: txt,
                    x: Math.round(r.x + r.width / 2),
                    y: Math.round(r.y + r.height / 2),
                    w: Math.round(r.width),
                    h: Math.round(r.height),
                });
            }
        }
        return out.slice(0, 20);
    }""")

    print("ESP32 visibles en 1280x800:", json.dumps(visibles_esp, ensure_ascii=False, indent=2))
    page.screenshot(path=f"{OUT}/10_esp32_1280.png")

    if visibles_esp:
        target = visibles_esp[0]
        page.mouse.click(target["x"], target["y"])
        page.wait_for_timeout(2500)
        page.screenshot(path=f"{OUT}/11_esp32_agregado.png")
        print("Click en:", target["text"], "en", target["x"], target["y"])

    browser.close()
