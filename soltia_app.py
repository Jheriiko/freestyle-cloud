#!/usr/bin/env python3
"""Soltia Studio: interfaz tactil (Textual) sobre soltia_pro y soltia_ui."""
import soltia_pro as s
import soltia_ui  # agrega el menu Herramientas y mejora la IA
from textual.app import App, ComposeResult
from textual.containers import VerticalScroll
from textual.widgets import Button, Footer, Header, Static, TabbedContent, TabPane

TITULOS = {"Proyecto": "Proyecto", "Juego": "Juego", "Compilar": "Compilar", "Ramas y versiones": "Ramas",
           "Inteligencia artificial": "IA", "Ajustes": "Ajustes", "Herramientas": "Herram."}
TEMAS = ["textual-dark", "dracula", "tokyo-night", "gruvbox", "nord", "monokai"]
COLOR = {"Compilar": "success", "Inteligencia artificial": "warning", "Juego": "primary"}


class SoltiaStudio(App):
    TITLE = "SOLTIA STUDIO"
    CSS = """
    #panel { height: auto; border: round $accent; padding: 0 1; margin: 0 1; }
    Button { width: 100%; margin: 0 1 1 1; }
    """
    BINDINGS = [("q", "quit", "Salir"), ("r", "refrescar", "Refrescar"), ("t", "tema", "Tema")]

    def compose(self) -> ComposeResult:
        yield Header(show_clock=True)
        yield Static("Cargando...", id="panel", markup=False)
        with TabbedContent():
            for g, (grupo, opciones) in enumerate(s.MENUS.items()):
                with TabPane(TITULOS.get(grupo, grupo), id=f"tab{g}"):
                    with VerticalScroll():
                        for i, (nombre, _) in enumerate(opciones):
                            yield Button(nombre, name=f"{grupo}|{i}", variant=COLOR.get(grupo, "default"))
        yield Footer()

    def on_mount(self) -> None:
        self.compilacion = "consultando..."
        self.action_refrescar()

    def pintar(self) -> None:
        cambios = len(s.sale("git", "status", "--porcelain").splitlines())
        self.query_one("#panel", Static).update(
            f"Rama: {s.rama()}   Sin guardar: {cambios}\n"
            f"Ultimo: {s.sale('git', 'log', '-1', '--format=%s')}\n"
            f"Compilacion: {self.compilacion}\n"
            f"IA: {'lista' if s.clave() else 'sin clave'}")

    def action_refrescar(self) -> None:
        self.pintar()
        self.run_worker(self.consultar, thread=True, exclusive=True)

    def consultar(self) -> None:  # en segundo plano para no congelar la pantalla
        estado = s.sale("gh", "run", "list", "--commit", s.sale("git", "rev-parse", "HEAD"), "--limit", "1",
                        "--json", "status,conclusion", "-q", '.[0] | .status + " " + .conclusion')
        nombres = {"completed success": "correcta", "completed failure": "FALLO", "in_progress": "en curso",
                   "queued": "en espera"}
        self.compilacion = nombres.get(estado.strip(), estado.strip() or "sin datos")
        self.call_from_thread(self.pintar)

    def action_tema(self) -> None:
        actual = TEMAS.index(self.theme) if self.theme in TEMAS else 0
        self.theme = TEMAS[(actual + 1) % len(TEMAS)]

    def on_button_pressed(self, event: Button.Pressed) -> None:
        grupo, i = event.button.name.split("|")
        nombre, funcion = s.MENUS[grupo][int(i)]
        with self.suspend():  # sale a la terminal normal para ver la salida y escribir
            print("\033[2J\033[H" + f"{s.C}=== {nombre} ==={s.N}\n")
            try:
                funcion()
            except (KeyboardInterrupt, EOFError):
                print("\nCancelado")
            except Exception as error:  # un fallo no debe cerrar la consola
                s.mal(f"Error: {error}")
            try:
                input("\nPulsa Enter para volver...")
            except (KeyboardInterrupt, EOFError):
                pass
        self.action_refrescar()


if __name__ == "__main__":
    s.cargar()
    if not s.raiz().is_dir():
        raise SystemExit(f"No existe el proyecto: {s.raiz()}")
    SoltiaStudio().run()
