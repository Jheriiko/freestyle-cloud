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

    colocado = False
    for objetivo in ["ESP32, 4 parts", "ESP32, 10 parts"]:
        loc = page.get_by_text(objetivo, exact=False).first
        if loc.count() > 0 and loc.is_visible():
            loc.click()
            page.wait_for_timeout(3000)
            print("Click para colocar:", objetivo)
            colocado = True
            break

    page.screenshot(path=f"{OUT}/07_esp32_en_bench.png")

    resumen = page.evaluate("""() => {
        const bodyText = (document.body.innerText || "").trim();
        const canvasCount = document.querySelectorAll("canvas").length;
        return {
            url: location.href,
            canvasCount,
            linesPreview: bodyText.split(/\\r?\\n/).map(s => s.trim()).filter(Boolean).slice(0, 35)
        };
    }""")
    resumen["colocado"] = colocado

    with open(f"{OUT}/07_escena_resumen.json", "w", encoding="utf-8") as f:
        json.dump(resumen, f, ensure_ascii=False, indent=2)

    print("Colocado:", colocado, "| Canvas:", resumen["canvasCount"])
    browser.close()
