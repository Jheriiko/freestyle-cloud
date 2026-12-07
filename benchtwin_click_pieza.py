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

    search_box = page.locator("input[placeholder*='Search parts' i]").first
    search_box.click()
    search_box.fill("ESP32")
    page.wait_for_timeout(2500)

    candidatos = page.evaluate("""() => {
        const res = [];
        for (const el of document.querySelectorAll("button, [role='button'], div, span, li, img, canvas")) {
            const r = el.getBoundingClientRect();
            if (r.width < 20 || r.height < 20) continue;
            if (r.x >= 0 && r.x < 260 && r.y > 170 && r.y < 760) {
                const txt = (el.innerText || el.alt || el.getAttribute("aria-label") || "").trim().replace(/\\s+/g, " ");
                res.push({
                    tag: el.tagName,
                    text: txt.slice(0, 60),
                    cx: Math.round(r.x + r.width / 2),
                    cy: Math.round(r.y + r.height / 2),
                    w: Math.round(r.width),
                    h: Math.round(r.height)
                });
            }
        }
        return res;
    }""")

    print("Candidatos en panel izquierdo:", json.dumps(candidatos[:15], ensure_ascii=False, indent=2))

    # Elegir el candidato mas compacto dentro de la lista (evitando el contenedor grande de todo el panel)
    tarjetas = [c for c in candidatos if 25 <= c["w"] <= 230 and 25 <= c["h"] <= 220]
    if tarjetas:
        pick = tarjetas[0]
        page.mouse.click(pick["cx"], pick["cy"])
        page.wait_for_timeout(2500)
        print("Click en tarjeta:", pick)

    estado = page.evaluate("""() => {
        const txt = document.body.innerText || "";
        const m = txt.match(/Parts\\s+\\d+[^\\n]*/i);
        return m ? m[0].trim() : "sin coincidencia";
    }""")
    print("Estado barra inferior:", estado)
    page.screenshot(path=f"{OUT}/13_pieza_agregada.png")
    browser.close()
