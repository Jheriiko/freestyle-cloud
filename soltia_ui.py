#!/usr/bin/env python3
"""Interfaz visual y herramientas extra para Soltia Pro."""
import shutil
from pathlib import Path
import soltia_pro as s
from rich.console import Console
from rich.panel import Panel
from rich.table import Table

con = Console()
ICONOS = ["📁", "🎮", "🔨", "🌿", "🤖", "⚙️", "🧰"]

def elegir(titulo, nombres):
    tabla = Table.grid(padding=(0, 2))
    principal = titulo == "SOLTIA PRO"
    for i, n in enumerate(nombres, 1):
        icono = ICONOS[(i - 1) % len(ICONOS)] if principal else "▸"
        tabla.add_row(f"[bold yellow]{i}[/]", f"{icono} {n}")
    tabla.add_row("[bold red]0[/]", "Salir" if principal else "Volver")
    con.print(Panel(tabla, title=f"[bold cyan]{titulo}[/]", border_style="magenta", expand=False))
    while True:
        e = con.input("[bold green]Opcion ›[/] ").strip()
        if e.isdigit() and int(e) <= len(nombres): return int(e)
        if e: s.mal("Opcion no valida")

claude_original = s.claude
def claude(sistema, mensaje):
    r = claude_original(sistema, mensaje)
    if r: con.rule("[cyan]Claude")
    return r

ESLINT = """export default [{
  files: ["**/*.js"],
  languageOptions: { ecmaVersion: "latest", sourceType: "script", globals: Object.fromEntries(
    ["window","document","localStorage","requestAnimationFrame","setTimeout","setInterval",
     "clearInterval","clearTimeout","console","Math","Date","JSON","Image","Audio","navigator",
     "performance"].map(n => [n, "readonly"])) },
  rules: { "no-undef": "error", "no-unused-vars": "warn", "no-dupe-keys": "error", "no-unreachable": "warn" }
}];
"""

def revisar():
    cfg = s.CFG_DIR / "eslint.config.mjs"
    s.CFG_DIR.mkdir(exist_ok=True); cfg.write_text(ESLINT)
    if s.run("eslint", "-c", str(cfg), "www/game.js")[0] == 0: s.ok("Sin errores")

def formatear():
    if shutil.which("prettier") and s.si("Reordenar el formato de game.js?") and s.respaldar():
        s.run("prettier", "--write", "--print-width", "120", "www/game.js")
    elif not shutil.which("prettier"): s.mal("Prettier no esta instalado")

def buscar():
    t = input("Texto a buscar: ").strip()
    if t: s.run("rg", "-n", "--", t, "www")

def editar():
    editor = shutil.which("micro") or shutil.which("nano")
    if not editor: return s.mal("No hay editor instalado")
    if s.respaldar(): s.run(editor, "www/game.js")

s.elegir = elegir
s.claude = claude
s.MENUS["Herramientas"] = [("Revisar codigo (ESLint)", revisar), ("Formatear (Prettier)", formatear),
    ("Buscar en el codigo", buscar), ("Editar game.js", editar),
    ("Ver codigo con colores", lambda: s.run("bat", "www/game.js")),
    ("Git visual (lazygit)", lambda: s.run("lazygit"))]

if __name__ == "__main__":
    s.main()
