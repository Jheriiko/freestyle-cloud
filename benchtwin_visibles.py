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

    # Buscar inputs y ver si alguno tiene tamano real
    inputs_info = page.evaluate("""() => {
        return Array.from(document.querySelectorAll("input, textarea")).map(el => {
            const r = el.getBoundingClientRect();
            return {
                tag: el.tagName,
                type: el.type || "",
                placeholder: el.placeholder || "",
                aria: el.getAttribute("aria-label") || "",
                x: Math.round(r.x), y: Math.round(r.y),
                w: Math.round(r.width), h: Math.round(r.height)
            };
        });
    }""")
    print("Inputs:", json.dumps(inputs_info, ensure_ascii=False))

    # Listar botones o elementos con tamano real (> 0) que contengan palabras clave
    visibles = page.evaluate("""() => {
        const out = [];
        for (const el of document.querySelectorAll("button, [role='button'], a, div, span")) {
            const r = el.getBoundingClientRect();
            if (r.width <= 0 || r.height <= 0) continue;
            const txt = (el.innerText || "").trim().replace(/\\s+/g, " ");
            if (!txt || txt.length > 45) continue;
            if (/parts|electronics|esp|search|add|build|code|simulat|wire|cable/i.test(txt)) {
                out.push({
                    tag: el.tagName,
                    text: txt,
                    x: Math.round(r.x), y: Math.round(r.y),
                    w: Math.round(r.width), h: Math.round(r.height)
                });
            }
        }
        return out.slice(0, 30);
    }""")
    print("Visibles clave:", json.dumps(visibles, ensure_ascii=False, indent=2))

    # Si hay un input visible, escribir ESP32 y luego buscar nodos ESP32 con w > 0 y h > 0
    for inp in inputs_info:
        if inp["w"] > 0 and inp["h"] > 0:
            page.mouse.click(inp["x"] + inp["w"] / 2, inp["y"] + inp["h"] / 2)
            page.keyboard.type("ESP32", delay=50)
            page.keyboard.press("Enter")
            page.wait_for_timeout(2500)
            break

    esp_visibles = page.evaluate("""() => {
        const out = [];
        for (const el of document.querySelectorAll("*")) {
            const r = el.getBoundingClientRect();
            if (r.width <= 0 || r.height <= 0) continue;
            const txt = (el.innerText || "").trim().replace(/\\s+/g, " ");
            if (!txt || txt.length > 70) continue;
            if (/esp32/i.test(txt)) {
                out.push({
                    tag: el.tagName,
                    text: txt,
                    x: Math.round(r.x), y: Math.round(r.y),
                    w: Math.round(r.width), h: Math.round(r.height)
                });
            }
        }
        return out.slice(0, 20);
    }""")
    print("ESP32 con tamaño > 0:", json.dumps(esp_visibles, ensure_ascii=False, indent=2))
    page.screenshot(path=f"{OUT}/09_visibles_esp32.png")
    browser.close()
