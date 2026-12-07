import base64
import http.server
import json
import os
import re
import shutil
import socketserver
import subprocess
import threading
import time
from playwright.sync_api import sync_playwright

os.environ.setdefault("PLAYWRIGHT_NODEJS_PATH", shutil.which("node") or "/data/data/com.termux/files/usr/bin/node")
os.environ.setdefault("PLAYWRIGHT_BROWSERS_PATH", os.path.expanduser("~/.cache/ms-playwright"))

OUT = "/sdcard/Download/benchtwin_play"
LIVE_IMG = f"{OUT}/live_frame.png"
os.makedirs(OUT, exist_ok=True)
EXE = "/data/data/com.termux/files/usr/bin/chromium-browser"
PORT = 8765

estado_actual = {
    "paso": "Iniciando...",
    "parts": "Parts 0",
    "url": "about:blank",
    "logs": [],
    "has_img": False,
    "dom_items": [],
}

def add_log(msg):
    estado_actual["logs"].append(msg)
    estado_actual["logs"] = estado_actual["logs"][-30:]
    print(msg, flush=True)

def abrir_navegador_externo(url):
    if shutil.which("termux-open-url"):
        try:
            subprocess.run(["termux-open-url", url], check=False)
            add_log(f"Lanzado en navegador externo via termux-open-url: {url}")
        except Exception as e:
            add_log(f"[warn termux-open-url] {e}")
    else:
        add_log(f"Abre manualmente en el navegador del celular: {url}")

class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/frame.png"):
            if os.path.exists(LIVE_IMG) and os.path.getsize(LIVE_IMG) > 0:
                with open(LIVE_IMG, "rb") as f:
                    data = f.read()
                self.send_response(200)
                self.send_header("Content-Type", "image/png")
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                self.wfile.write(data)
            else:
                self.send_response(404)
                self.end_headers()
            return

        if self.path == "/" or self.path.startswith("/index"):
            logs_html = "<br>".join(estado_actual["logs"])
            dom_html = "<br>".join(json.dumps(x, ensure_ascii=False) for x in estado_actual["dom_items"][-12:])
            img_tag = (
                '<img id="screen" src="/frame.png?t=' + str(time.time()) + '" alt="Vista">'
                if estado_actual["has_img"]
                else "<p><i>Sin captura PNG disponible en este frame; revisa estado y DOM abajo.</i></p>"
            )
            html = f"""<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta http-equiv="refresh" content="2">
  <title>Benchtwin Live - Termux</title>
  <style>
    body {{ margin: 0; background: #111; color: #eee; font-family: monospace; padding: 10px; }}
    .bar {{ padding: 8px; background: #1e1e1e; border: 1px solid #333; margin-bottom: 10px; font-size: 13px; }}
    .box {{ background: #181818; border: 1px solid #2c2c2c; padding: 8px; font-size: 11px; white-space: pre-wrap; margin-bottom: 10px; }}
    img {{ max-width: 100%; height: auto; display: block; margin: 10px auto; border: 1px solid #444; }}
  </style>
</head>
<body>
  <div class="bar">Paso: <b>{estado_actual["paso"]}</b> | <b>{estado_actual["parts"]}</b><br>URL: {estado_actual["url"]}</div>
  {img_tag}
  <div class="box"><b>DOM / Coordenadas detectadas:</b><br>{dom_html or "ninguna"}</div>
  <div class="box"><b>Logs:</b><br>{logs_html}</div>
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

def snap(page, cdp, paso_texto, tomar_png=True):
    estado_actual["paso"] = paso_texto
    try:
        estado_actual["url"] = page.url
        txt = page.evaluate("() => document.body ? (document.body.innerText || '') : ''")
        m = re.search(r"Parts\s+\d+[^\n]*", txt, re.I)
        estado_actual["parts"] = m.group(0).strip() if m else "Parts ?"

        estado_actual["dom_items"] = page.evaluate("""() => {
            const out = [];
            for (const el of document.querySelectorAll("button, [role='button'], div, span, li")) {
                const r = el.getBoundingClientRect();
                if (r.width < 12 || r.height < 12) continue;
                const t = (el.innerText || "").trim().replace(/\\s+/g, " ");
                if (!t || t.length > 45) continue;
                if (/esp|part|solid|elec|add|bench|search|box|led|oled|wire|code|sim/i.test(t)) {
                    out.push({
                        tag: el.tagName,
                        t,
                        x: Math.round(r.x),
                        y: Math.round(r.y),
                        w: Math.round(r.width),
                        h: Math.round(r.height)
                    });
                }
            }
            return out.slice(0, 20);
        }""")
    except Exception as e:
        add_log(f"[warn lect] {e}")

    if tomar_png:
        try:
            res = cdp.send("Page.captureScreenshot", {"format": "png"})
            b64 = res.get("data", "")
            if b64:
                with open(LIVE_IMG, "wb") as f:
                    f.write(base64.b64decode(b64))
                estado_actual["has_img"] = True
        except Exception as e:
            add_log(f"[sin png] {e}")

    add_log(f"[{paso_texto}] -> {estado_actual['parts']}")

def run_server():
    with socketserver.TCPServer(("127.0.0.1", PORT), Handler) as httpd:
        httpd.serve_forever()

threading.Thread(target=run_server, daemon=True).start()
visor_url = f"http://127.0.0.1:{PORT}"
add_log(f"Servidor visor activo en {visor_url}")
abrir_navegador_externo(visor_url)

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
    cdp = context.new_cdp_session(page)

    snap(page, cdp, "Iniciando navegador", tomar_png=False)
    page.goto("https://benchtwin.com/#/", wait_until="domcontentloaded", timeout=60000)
    page.wait_for_timeout(8000)
    snap(page, cdp, "Benchtwin cargado", tomar_png=True)

    search_box = page.locator("input[placeholder*='Search parts' i]").first
    if search_box.count() > 0:
        search_box.click()
        search_box.fill("ESP32")
        page.wait_for_timeout(2500)
        snap(page, cdp, "Buscando ESP32", tomar_png=True)

    for y in [200, 240, 280, 320, 360]:
        page.mouse.click(115, y)
        page.wait_for_timeout(1200)
        snap(page, cdp, f"Click en lista y={y}", tomar_png=True)
        if not estado_actual["parts"].startswith("Parts 0"):
            break

    add_log("Proceso terminado. Visor abierto en navegador externo (CTRL+C para salir).")
    time.sleep(45)
    browser.close()
