#!/usr/bin/env python3
"""Consola Soltia Pro. Solo usa la libreria estandar de Python."""
import difflib, functools, getpass, http.server, json, os, re, shutil, subprocess
import threading, time, urllib.error, urllib.request
from pathlib import Path

CFG_DIR = Path.home() / ".soltia"
CFG = CFG_DIR / "config.json"
DEF = {"proyecto": "~/wind-of-soltia-apk", "salida": "/sdcard/Download", "modelo": "claude-sonnet-5-5",
       "max_tokens": 16000, "puerto": 8080, "api_key": ""}
API = os.environ.get("SOLTIA_API_URL", "https://api.anthropic.com/v1/messages")
V, R, A, C, N = "\033[32m", "\033[31m", "\033[33m", "\033[36m", "\033[0m"
cfg = dict(DEF)
servidor = None

def cargar():
    if CFG.exists():
        try: cfg.update(json.loads(CFG.read_text()))
        except ValueError: print(R + "config.json danado, uso valores por defecto" + N)

def guardar():
    CFG_DIR.mkdir(mode=0o700, exist_ok=True)
    CFG.write_text(json.dumps(cfg, indent=2))
    CFG.chmod(0o600)

def raiz(): return Path(cfg["proyecto"]).expanduser()
def salida(): return Path(cfg["salida"]).expanduser()
def si(texto): return input(f"{A}{texto} (s/n): {N}").strip().lower() == "s"
def ok(t): print(V + t + N)
def mal(t): print(R + t + N)

def run(*cmd, capturar=False):
    try:
        p = subprocess.run(cmd, cwd=raiz(), text=True, capture_output=capturar)
    except FileNotFoundError:
        mal(f"No esta instalado: {cmd[0]}")
        return (1, "")
    return (p.returncode, ((p.stdout or "") + (p.stderr or "")).strip() if capturar else "")

def sale(*cmd):
    codigo, texto = run(*cmd, capturar=True)
    return texto if codigo == 0 else ""

def rama(): return sale("git", "branch", "--show-current")

def revisar_js(ruta):
    codigo, texto = run("node", "--check", str(ruta), capturar=True)
    if codigo: mal(texto)
    return codigo == 0

# ---------- respaldos y versiones ----------
def respaldar(archivo="www/game.js"):
    origen = raiz() / archivo
    if not origen.exists():
        mal(f"No existe {archivo}"); return False
    destino = salida() / "soltia_respaldos"
    destino.mkdir(parents=True, exist_ok=True)
    nombre = destino / f"{origen.stem}-{time.strftime('%Y%m%d-%H%M%S')}-{time.time_ns() % 1000000}{origen.suffix}"
    shutil.copy(origen, nombre)
    ok(f"Respaldo: {nombre}")
    return True

def instalar():
    nuevo, actual = salida() / "game.js", raiz() / "www/game.js"
    if not nuevo.exists(): return mal("Falta game.js en Descargas")
    if not revisar_js(nuevo): return mal("No se instala: tiene errores")
    antes = len(actual.read_text().splitlines()) if actual.exists() else 0
    print(f"Lineas: {antes} -> {len(nuevo.read_text().splitlines())}")
    run("git", "--no-pager", "diff", "--no-index", "--stat", str(actual), str(nuevo))
    if si("Reemplazar el juego actual?") and respaldar():
        shutil.copy(nuevo, actual); ok("Instalado")

def recuperar():
    run("git", "--no-pager", "log", "--format=%h  %ad  %s", "--date=short", "-20", "--", "www/game.js")
    h = input("Codigo de version (Enter cancela): ").strip()
    if not h: return
    p = subprocess.run(["git", "show", f"{h}:www/game.js"], cwd=raiz(), capture_output=True)
    if p.returncode: return mal("Codigo no encontrado")
    modo = input("1) Copiar a Descargas  2) Restaurar en el proyecto: ").strip()
    if modo == "1":
        (salida() / f"game-{h}.js").write_bytes(p.stdout); ok(f"Copiada como game-{h}.js")
    elif modo == "2" and respaldar():
        (raiz() / "www/game.js").write_bytes(p.stdout); ok("Restaurada. Publica para compilarla")

# ---------- compilacion ----------
def id_compilacion():
    return sale("gh", "run", "list", "--commit", sale("git", "rev-parse", "HEAD"), "--limit", "1",
                "--json", "databaseId", "-q", ".[0].databaseId")

def descargar():
    i = id_compilacion()
    if not i: return mal("No hay compilacion de este commit")
    tmp = CFG_DIR / "descarga"
    shutil.rmtree(tmp, ignore_errors=True)
    if run("gh", "run", "download", i, "-n", "WindOfSoltia-APK", "-D", str(tmp))[0]: return
    apk = salida() / f"WindOfSoltia-{time.strftime('%m%d-%H%M')}.apk"
    shutil.copy(tmp / "app-debug.apk", apk)
    shutil.rmtree(tmp, ignore_errors=True)
    ok(f"APK listo: {apk}")

def publicar():
    if not revisar_js(raiz() / "www/game.js"): return
    if run("npx", "cap", "sync", "android")[0]: return mal("Fallo cap sync")
    if run("git", "add", "www", "j2me-soltia")[0]: return
    if run("git", "diff", "--cached", "--quiet")[0]:
        run("git", "--no-pager", "diff", "--cached", "--stat")
        if not si("Publicar estos cambios?"): return
        msg = input("Describe el cambio: ").strip() or "Actualizar juego"
        if run("git", "commit", "-m", msg)[0]: return
    if run("git", "push", "-u", "origin", rama())[0]: return mal("Fallo el push")
    i = ""
    for _ in range(20):
        i = id_compilacion()
        if i: break
        time.sleep(3)
    if not i: return mal("No aparecio compilacion (puede que solo compile la rama main)")
    if run("gh", "run", "watch", i, "--exit-status")[0]:
        mal("Fallo la compilacion. Usa IA > Explicar error")
    else:
        descargar()
    print("\a", end="")

def ver_error():
    i = id_compilacion()
    if i: run("gh", "run", "view", i, "--log-failed")
    else: mal("No hay compilacion de este commit")

# ---------- ramas y etiquetas ----------
def crear_rama():
    n = input("Nombre de la rama nueva (ej: prueba-musica): ").strip()
    if n: run("git", "switch", "-c", n)

def cambiar_rama():
    run("git", "branch")
    n = input("Cambiar a: ").strip()
    if n: run("git", "switch", n)

def unir_rama():
    actual = rama()
    if actual == "main": return mal("Primero cambiate a la rama que quieres unir a main")
    if sale("git", "status", "--porcelain"): return mal("Hay cambios sin guardar. Publica primero")
    if si(f"Unir '{actual}' a main?") and not run("git", "switch", "main")[0]:
        if run("git", "merge", "--no-ff", "--no-edit", actual)[0]:
            run("git", "merge", "--abort"); run("git", "switch", actual); mal("Conflicto: no se unio nada")
        else: ok("Unida. Publica para compilar")

def etiquetar():
    run("git", "tag", "--sort=-creatordate")
    n = input("Nueva version (ej: v1.3, Enter cancela): ").strip()
    if n and not run("git", "tag", "-a", n, "-m", n)[0]: run("git", "push", "origin", n)

# ---------- vista previa ----------
def vista_previa():
    global servidor
    if servidor:
        servidor.shutdown(); servidor.server_close(); servidor = None
        return ok("Vista previa detenida")
    class Silencio(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a): pass
    manejador = functools.partial(Silencio, directory=str(raiz() / "www"))
    try: servidor = http.server.ThreadingHTTPServer(("127.0.0.1", int(cfg["puerto"])), manejador)
    except OSError as e: return mal(f"No se pudo abrir el puerto: {e}")
    threading.Thread(target=servidor.serve_forever, daemon=True).start()
    url = f"http://localhost:{cfg['puerto']}"
    ok(f"Abre {url} en tu navegador (elige esta opcion otra vez para detener)")
    if shutil.which("termux-open-url"): subprocess.run(["termux-open-url", url])

# ---------- inteligencia artificial ----------
def clave(): return os.environ.get("ANTHROPIC_API_KEY") or cfg["api_key"]

def claude(sistema, mensaje):
    if not clave(): mal("Falta la clave: Ajustes > Clave API"); return None
    print(f"Se enviaran unos {len(mensaje)//1000} mil caracteres a la API (consume saldo).")
    if not si("Continuar?"): return None
    cuerpo = {"model": cfg["modelo"], "max_tokens": int(cfg["max_tokens"]), "system": sistema,
              "messages": [{"role": "user", "content": mensaje}]}
    pet = urllib.request.Request(API, data=json.dumps(cuerpo).encode(), headers={
        "x-api-key": clave(), "anthropic-version": "2023-06-01", "content-type": "application/json"})
    print("Pensando... (puede tardar unos minutos)")
    try:
        with urllib.request.urlopen(pet, timeout=600) as r: d = json.load(r)
    except urllib.error.HTTPError as e:
        mal(f"Error {e.code}: {e.read().decode(errors='replace')[:600]}"); return None
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        mal(f"Sin conexion: {e}"); return None
    if d.get("stop_reason") == "max_tokens": mal("Respuesta cortada: pide algo mas pequeno o sube max_tokens")
    return "".join(b.get("text", "") for b in d.get("content", []) if b.get("type") == "text")

def codigo_actual(): return (raiz() / "www/game.js").read_text()

def explicar_error():
    i = id_compilacion()
    log = sale("gh", "run", "view", i, "--log-failed") if i else ""
    if not log: return mal("No hay error de compilacion en este commit")
    r = claude("Eres un experto en Android, Capacitor y GitHub Actions. Responde en espanol, breve.",
               "Explica la causa y como arreglarlo:\n" + log[-15000:])
    if r: print(r)

def preguntar():
    q = input("Tu pregunta sobre el juego: ").strip()
    if q:
        r = claude("Revisas un juego en JavaScript canvas. Responde en espanol, concreto, sin markdown complejo.",
                   f"{q}\n\n<game.js>\n{codigo_actual()}\n</game.js>")
        if r: print(r)

BLOQUE = re.compile(r"^<<<<<<< BUSCAR\n(.*?)^=======\n(.*?)^>>>>>>> FIN", re.S | re.M)

def aplicar_bloques(original, respuesta):
    nuevo, bloques = original, BLOQUE.findall(respuesta)
    if not bloques: raise ValueError("La respuesta no trae cambios aplicables")
    for buscar, poner in bloques:
        if nuevo.count(buscar) != 1: raise ValueError("Un cambio no coincide exactamente con el codigo")
        nuevo = nuevo.replace(buscar, poner)
    return nuevo

def modificar():
    pedido = input("Que quieres crear, arreglar o mejorar?: ").strip()
    if not pedido: return
    original = codigo_actual()
    r = claude("Modificas game.js. Haz el cambio mas pequeno posible. Explica en espanol en 2 lineas y luego "
               "da cada cambio exactamente asi:\n<<<<<<< BUSCAR\ntexto exacto y unico del archivo\n=======\n"
               "texto nuevo\n>>>>>>> FIN", f"{pedido}\n\n<game.js>\n{original}\n</game.js>")
    if not r: return
    try: nuevo = aplicar_bloques(original, r)
    except ValueError as e:
        print(r); return mal(f"No se aplico nada: {e}")
    print(r.split("<<<<<<< BUSCAR")[0])
    for linea in difflib.unified_diff(original.splitlines(), nuevo.splitlines(), "actual", "propuesto", lineterm=""):
        print((V if linea.startswith("+") else R if linea.startswith("-") else "") + linea + N)
    CFG_DIR.mkdir(exist_ok=True)
    prueba = CFG_DIR / "propuesta.js"
    prueba.write_text(nuevo)
    if not revisar_js(prueba): return mal("La propuesta tiene errores: descartada")
    if si("Aplicar el cambio?") and respaldar():
        (raiz() / "www/game.js").write_text(nuevo); ok("Aplicado. Pruebalo en la vista previa antes de publicar")

# ---------- ajustes ----------
def poner_clave():
    k = getpass.getpass("Pega tu clave API (no se vera; Enter cancela): ").strip()
    if k: cfg["api_key"] = k; guardar(); ok("Clave guardada solo en este telefono")

def borrar_clave():
    cfg["api_key"] = ""; guardar(); ok("Clave borrada")

def ajuste(nombre):
    v = input(f"{nombre} [{cfg[nombre]}]: ").strip()
    if not v: return
    if isinstance(DEF[nombre], int):
        if not v.isdigit(): return mal("Debe ser un numero")
        v = int(v)
    cfg[nombre] = v; guardar(); ok("Guardado")

def diagnostico():
    for h in ("git", "gh", "node", "npx", "python"):
        print(f"{h:8}", V + "OK" + N if shutil.which(h) else R + "FALTA" + N)
    print("proyecto", V + "OK" + N if (raiz() / "www/game.js").exists() else R + "no encontrado" + N)
    print("descargas", V + "OK" + N if os.access(salida(), os.W_OK) else R + "sin permiso" + N)
    print("clave API", "configurada" if clave() else "sin configurar")
    run("gh", "auth", "status")

MENUS = {
    "Proyecto": [("Estado", lambda: run("git", "status", "--short", "--branch")),
                 ("Historial", lambda: run("git", "--no-pager", "log", "--oneline", "-20")),
                 ("Ver cambios sin guardar", lambda: run("git", "--no-pager", "diff", "--stat")),
                 ("Traer cambios de GitHub", lambda: run("git", "pull", "--ff-only")),
                 ("Diagnostico", diagnostico)],
    "Juego": [("Instalar game.js de Descargas", instalar), ("Crear respaldo", respaldar),
              ("Recuperar version anterior", recuperar),
              ("Revisar errores de sintaxis", lambda: revisar_js(raiz() / "www/game.js") and ok("Sin errores de sintaxis")),
              ("Vista previa en navegador (abrir/cerrar)", vista_previa)],
    "Compilar": [("Publicar y compilar APK", publicar), ("Descargar APK", descargar), ("Ver error", ver_error)],
    "Ramas y versiones": [("Crear rama", crear_rama), ("Cambiar de rama", cambiar_rama),
                          ("Unir rama a main", unir_rama), ("Etiquetar version", etiquetar)],
    "Inteligencia artificial": [("Preguntar sobre el codigo", preguntar), ("Crear, arreglar o mejorar", modificar),
                                ("Explicar error de compilacion", explicar_error)],
    "Ajustes": [("Clave API", poner_clave), ("Borrar clave API", borrar_clave),
                ("Modelo", lambda: ajuste("modelo")), ("Maximo de tokens", lambda: ajuste("max_tokens")),
                ("Carpeta del proyecto", lambda: ajuste("proyecto")), ("Carpeta de salida", lambda: ajuste("salida")),
                ("Puerto de vista previa", lambda: ajuste("puerto"))],
}

def elegir(titulo, nombres):
    print(f"\n{C}=== {titulo} ==={N}")
    for i, n in enumerate(nombres, 1): print(f"{i}) {n}")
    print("0) Volver" if titulo != "SOLTIA PRO" else "0) Salir")
    while True:
        e = input("Opcion: ").strip()
        if e.isdigit() and int(e) <= len(nombres): return int(e)
        if e: mal("Opcion no valida")

def main():
    cargar()
    if not raiz().is_dir(): return mal(f"No existe el proyecto: {raiz()}")
    try:
        while True:
            print(f"\nRama: {rama()} | Ultimo: {sale('git', 'log', '-1', '--format=%s')}")
            grupos = list(MENUS)
            g = elegir("SOLTIA PRO", grupos)
            if not g: break
            while True:
                opciones = MENUS[grupos[g - 1]]
                o = elegir(grupos[g - 1], [n for n, _ in opciones])
                if not o: break
                try: opciones[o - 1][1]()
                except KeyboardInterrupt: print("\nCancelado")
                except OSError as e: mal(f"Error: {e}")
    except (KeyboardInterrupt, EOFError):
        print()

if __name__ == "__main__":
    main()
