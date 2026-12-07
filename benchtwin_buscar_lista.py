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
    if search_box.count() > 0:
        box = search_box.bounding_box()
        print("Caja Search parts:", box)
        search_box.click()
        search_box.fill("ESP32")
        page.wait_for_timeout(2500)

    diag = page.evaluate("""() => {
        const inp = document.querySelector("input[placeholder*='Search parts' i]");
        const allText = [];
        for (const el of document.querySelectorAll("button, div, span, li, p, h1, h2, h3, h4")) {
            const r = el.getBoundingClientRect();
            if (r.width < 15 || r.height < 12) continue;
            const t = (el.innerText || "").trim().replace(/\\s+/g, " ");
            if (!t || t.length > 60) continue;
            if (/esp|32|part|board|module|sensor|oled|micro|amp|wire|cable|drag|click/i.test(t)) {
                allText.push({
                    tag: el.tagName,
                    text: t,
                    x: Math.round(r.x),
                    y: Math.round(r.y),
                    w: Math.round(r.width),
                    h: Math.round(r.height)
                });
            }
        }
        return {
            inputValue: inp ? inp.value : null,
            shadowHosts: Array.from(document.querySelectorAll("*")).filter(e => e.shadowRoot).length,
            matches: allText.slice(0, 35)
        };
    }""")

    print("Diagnostico:", json.dumps(diag, ensure_ascii=False, indent=2))
    page.screenshot(path=f"{OUT}/12_diag_esp32.png")
    browser.close()
