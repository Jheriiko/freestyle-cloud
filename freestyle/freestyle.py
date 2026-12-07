#!/usr/bin/env python3
"""
FREESTYLE "DESDE TERMUX" - motor de MIDI independiente (no usa cumbia_pro.py).
Boom-bap/trap suave, 88 BPM, con cambios de textura por sección (beat switch,
silencios, rolls de hi-hat) para que suene a algo tocado/improvisado y no a
un loop repetido sin pensar. Genera SOLO el instrumental + metrónomo en MIDI;
tú le pones la voz grabándote encima (no usa voz sintética para el final).

INSTALACIÓN COMPLETA (Termux, una sola vez):
    pkg update -y
    pkg install -y python fluidsynth ffmpeg
    pip install --break-system-packages mido          # opcional, no se usa aquí pero no estorba
    termux-setup-storage                               # para poder exportar a Descargas

    Soundfont: necesitas un archivo .sf2 en esta carpeta (o en ~/storage/downloads/).
    Si ya tienes "Apollo GMGS v1.105.sf2" de tu proyecto de cumbia, sirve igual
    (son los mismos instrumentos General MIDI: batería, bajo, piano/synth).

USO:
    python3 freestyle.py --generar      crea freestyle_instrumental.wav/.mid y freestyle_click.mid
    python3 freestyle.py --tiempos      muestra en qué segundo entra cada sección
    python3 freestyle.py --letra        imprime la letra con su sección y tiempo de entrada

    BPM=92 python3 freestyle.py --generar     cambia el tempo
    SF2=/ruta/a/tu.sf2 python3 freestyle.py --generar   fuerza un soundfont concreto

GRABAR TU VOZ ENCIMA (manual, sin automatizar aún):
    1) python3 freestyle.py --generar
    2) Reproduce salida_freestyle/freestyle_instrumental.wav con audífonos:
       mpv salida_freestyle/freestyle_instrumental.wav
    3) En otra sesión de Termux, graba tu voz mientras escuchas:
       termux-microphone-record -f mi_voz.m4a -e aac -r 44100 -c 1 -b 128 -l 0
       (termux-microphone-record -q para detener)
    4) Mezclar voz + instrumental con efectos (ver sección EFECTOS abajo):
       python3 freestyle.py --mezclar mi_voz.m4a
       -> crea salida_freestyle/freestyle_final.mp3 y freestyle_voz.mp3 (solo voz con efectos)
"""
import glob
import math
import os
import random
import re
import shutil
import subprocess
import sys

BPM = float(os.environ.get("BPM", 88))
BEAT = 60.0 / BPM
TPQ = 480                      # ticks por pulso (negra)
COLA = 4.0                     # segundos de cola al final
NOMBRE = "freestyle"
SALIDA = "salida_freestyle"
NULO = subprocess.DEVNULL

# Canales General MIDI
PIANO, BAJO, SYNTH, PERC = 0, 1, 2, 9
# Percusión GM
BOMBO, CAJA, CAJA_ARO, HIHAT_C, HIHAT_A, CRASH, RIDE = 36, 38, 37, 42, 46, 49, 51

# ======================= LETRA (con tiempo de entrada por sección) =======================
# Formato: (sección, [líneas]) - cada línea se reparte proporcional dentro de su sección.
LETRA = [
    ("Estrofa 1", [
        "Sin estudio, sin cabina, solo yo y mi pantalla rota,",
        "tecleando de madrugada, mientras el barrio se agota.",
        "No tengo plata pa' ingeniero, ni pa' un micrófono bueno,",
        "pero tengo una idea en la cabeza y un celular lleno.",
        "Python en la mano, el beat lo hice yo,",
        "nadie me regaló nada, nadie me lo enseñó.",
        "Busqué, rompí, armé, borré y lo volví a hacer,",
        "hasta que el código sonó como yo quería que suene.",
    ]),
    ("Pre-estribillo", [
        "Y si se ríen que se rían, yo sigo en lo mío,",
        "construyendo con las manos lo que sueño de vacío.",
    ]),
    ("Estribillo", [
        "Desde Termux yo compongo, (¡eh!)",
        "sin estudio, sin dinero, (¡eh!)",
        "lo que tú pagas en caro yo lo saco de mi cuero.",
        "Línea por línea voy escribiendo mi vuelo,",
        "y esto que estás escuchando lo armé yo desde el suelo.",
    ]),
    ("Estrofa 2", [
        "Dicen que no se puede, yo les digo: miren esto,",
        "un beat, una letra, y mi voz puesta en su puesto.",
        "No necesito sello pa' que esto valga la pena,",
        "cada compás que suena es mi guerra, es mi condena.",
        "Y si fallo lo repito, y si truena lo repaso,",
        "porque el que no se cansa siempre llega más despacio, pero llega, y eso basta.",
    ]),
    ("Pre-estribillo 2", [
        "Y si se ríen que se rían, ya los dejé muy atrás,",
        "lo que empezó en silencio hoy se escucha de verdad.",
    ]),
    ("Estribillo final", [
        "Desde Termux yo compongo, (¡eh!)",
        "sin estudio, sin dinero, (¡eh!)",
        "lo que tú pagas en caro yo lo saco de mi cuero.",
        "Línea por línea voy escribiendo mi vuelo,",
        "y esto que estás escuchando lo armé yo desde el suelo.",
    ]),
    ("Cierre", [
        "Así que guarda silencio y dale play otra vez,",
        "esto nació de la nada y se escucha, ¿ves?",
    ]),
]

# ======================= ESTRUCTURA (compases por sección + textura) =======================
# textura: "vacio"=solo batería ligera  "lleno"=todo  "subida"=crece  "acapela"=casi nada
SECCIONES = [
    ("Intro",           4,  dict(textura="vacio",  break_dj=True)),
    ("Estrofa 1",       8,  dict(textura="vacio")),
    ("Pre-estribillo",  4,  dict(textura="subida")),
    ("Estribillo",      8,  dict(textura="lleno",  crash=True)),
    ("Interludio",      2,  dict(textura="break",  break_dj=True)),
    ("Estrofa 2",       8,  dict(textura="vacio_mitad")),   # beat switch a mitad
    ("Pre-estribillo 2",4,  dict(textura="subida")),
    ("Estribillo final",8,  dict(textura="lleno",  crash=True, trans=2)),
    ("Cierre",          4,  dict(textura="acapela", trans=2)),
]
COMPASES = sum(c for _, c, _ in SECCIONES)


# ======================= ESCRITOR MIDI (formato 0, puro Python) =======================
def vlq(n):
    """Variable Length Quantity, como pide el estándar MIDI."""
    b = [n & 0x7F]
    n >>= 7
    while n:
        b.append((n & 0x7F) | 0x80)
        n >>= 7
    return bytes(reversed(b))


class Pista:
    def __init__(self):
        self.ev = []   # (tick, prioridad, bytes)

    def nota(self, tick, dur, canal, nt, vel):
        if vel <= 0 or dur <= 0:
            return
        t = max(0, int(tick))
        self.ev.append((t, 1, bytes([0x90 | canal, nt & 127, max(1, min(127, int(vel)))])))
        self.ev.append((t + int(dur), 0, bytes([0x80 | canal, nt & 127, 0])))

    def programa(self, tick, canal, prog):
        self.ev.append((max(0, int(tick)), 2, bytes([0xC0 | canal, prog & 127])))

    def control(self, tick, canal, cc, valor):
        self.ev.append((max(0, int(tick)), 2, bytes([0xB0 | canal, cc & 127, valor & 127])))

    def tempo(self, tick, bpm):
        us = int(60000000 / bpm)
        self.ev.append((max(0, int(tick)), 3, bytes([0xFF, 0x51, 0x03]) + us.to_bytes(3, "big")))

    def meta(self, tick, datos):
        self.ev.append((max(0, int(tick)), 3, datos))

    def a_bytes(self, fin_tick):
        self.ev.sort(key=lambda e: (e[0], e[1]))
        out, prev = bytearray(), 0
        for t, _, data in self.ev:
            out += vlq(t - prev) + data
            prev = t
        out += vlq(max(0, int(fin_tick) - prev)) + b"\xFF\x2F\x00"
        cab = b"MThd" + (6).to_bytes(4, "big") + (0).to_bytes(2, "big") + \
              (1).to_bytes(2, "big") + TPQ.to_bytes(2, "big")
        pista = b"MTrk" + len(out).to_bytes(4, "big") + bytes(out)
        return cab + pista


# ======================= GENERADOR DE PATRONES =======================
def golpe(p, base, beat_frac, nt, vel, dur=0.12, suelta=0):
    t = base + (beat_frac + random.uniform(-0.01, 0.01)) * TPQ
    p.nota(t, dur * TPQ, PERC, nt, max(1, min(127, int(vel + random.randint(-6, 6) + suelta))))


def bateria(p, base, c, nb):
    """Patrón boom-bap/trap con variaciones por textura."""
    tex = c["textura"]
    if tex == "vacio" or (tex == "vacio_mitad" and c["i"] < nb // 2):
        golpe(p, base, 0, BOMBO, 92)
        golpe(p, base, 2, CAJA, 88)
        for h in (0, .5, 1, 1.5, 2, 2.5, 3, 3.5):
            golpe(p, base, h, HIHAT_C, 48 if h % 1 == 0 else 36, .06)
    elif tex == "acapela":
        if c["i"] % 2 == 0:
            golpe(p, base, 0, CAJA_ARO, 60, .1)
    elif tex == "break":
        for s in range(8):
            golpe(p, base, s / 2, HIHAT_A if s % 2 else HIHAT_C, 40 + s * 4, .08)
    else:   # subida, lleno, vacio_mitad-segunda-mitad
        golpe(p, base, 0, BOMBO, 100)
        golpe(p, base, 1.75, BOMBO, 72)
        golpe(p, base, 2, CAJA, 96)
        golpe(p, base, 3.75, CAJA_ARO, 60)
        pasos = 8 if tex != "subida" else 12
        for s in range(pasos):
            h = s * 4.0 / pasos
            roll = c.get("relleno_final") and c["ultimo"] and h >= 2.5
            golpe(p, base, h, HIHAT_A if (s % 3 == 0 or roll) else HIHAT_C,
                  55 + (18 if roll else 0) + (s if roll else 0) * 2, .06)
        if c.get("crash") and c["i"] == 0:
            golpe(p, base, 0, CRASH, 76, 1.6)
    if c.get("break_dj") and c["i"] == nb - 1:   # scratch/roll final de intro o interludio
        for s in range(6):
            golpe(p, base, 2 + s / 3, HIHAT_A, 50 + s * 8, .1)


def bajo_y_melodia(p, base, c, tr):
    """Nota de bajo + loop mínimo de piano/synth, casi hipnótico (la voz es la protagonista)."""
    tex = c["textura"]
    raiz = (41, 36, 38, 41)[c["sec"] % 4] + tr   # recorre unas pocas raíces graves
    if tex not in ("acapela",):
        p.nota(base, 1.9 * TPQ, BAJO, raiz, 86 if tex in ("lleno", "subida") else 66)
        p.nota(base + 2 * TPQ, 1.9 * TPQ, BAJO, raiz, 82 if tex in ("lleno", "subida") else 62)
    if tex in ("subida", "lleno"):
        acorde = (raiz + 12, raiz + 15, raiz + 19) if c["sec"] % 2 == 0 else (raiz + 12, raiz + 16, raiz + 19)
        for nt in acorde:
            p.nota(base, 3.8 * TPQ, SYNTH, nt, 46 if tex == "subida" else 58)
    elif tex == "vacio" and c["i"] % 4 == 3:     # un adorno suelto cada 4 compases, no todo el rato
        p.nota(base + 2.5 * TPQ, .5 * TPQ, SYNTH, raiz + 12, 50)


def construir_midi(modo="inst"):
    """modo: inst (solo instrumental) | click (cuenta + metrónomo de guía)."""
    random.seed(7)
    off = 2 if modo == "click" else 0
    p = Pista()
    p.tempo(0, BPM)
    p.meta(0, b"\xFF\x58\x04\x04\x02\x18\x08")
    p.programa(0, PIANO, 4)     # Rhodes/E.Piano - cálido, no clásico
    p.programa(0, BAJO, 33)     # bajo eléctrico dedos
    p.programa(0, SYNTH, 89)    # pad synth suave
    for canal, vol, pan, rev in ((PIANO, 92, 60, 40), (BAJO, 108, 64, 10),
                                  (SYNTH, 80, 48, 50), (PERC, 104, 64, 20)):
        p.control(0, canal, 7, vol)
        p.control(0, canal, 10, pan)
        p.control(0, canal, 91, rev)

    if modo == "click":
        for b in range(8):
            golpe(p, b * TPQ, 0, RIDE if b % 4 == 0 else CAJA_ARO, 110 if b % 4 == 0 else 80, .08)

    k = 0
    for si, (nombre, nb, o) in enumerate(SECCIONES):
        for i in range(nb):
            c = dict(o, sec=si, i=i, nombre=nombre, ultimo=(i == nb - 1), relleno_final=o.get("crash"))
            base = (k + off) * 4 * TPQ
            if modo == "click":
                for b in range(4):
                    golpe(p, base, b, RIDE if b == 0 else CAJA_ARO, 72 if b == 0 else 52, .07)
            else:
                bateria(p, base, c, nb)
                bajo_y_melodia(p, base, c, o.get("trans", 0))
            k += 1

    # ritardando suave en las dos últimas barras del cierre (final humano, no corte seco)
    k0 = COMPASES - 2
    for j in range(6):
        p.tempo(((k0 + off) * 4 + 2 + j) * TPQ, BPM * (1 - 0.025 * (j + 1)))

    fin = ((COMPASES + off) * 4 + COLA / BEAT) * TPQ
    return p.a_bytes(fin)


# ======================= RENDER DE AUDIO =======================
def buscar_sf2():
    if os.environ.get("SF2") and os.path.isfile(os.environ["SF2"]):
        return os.environ["SF2"]
    home = os.path.expanduser("~")
    for pat in ("*.sf2", "Apollo*.sf2", home + "/storage/downloads/**/*.sf2",
                "/storage/emulated/0/Download/**/*.sf2", home + "/cumbia/*.sf2"):
        for f in sorted(glob.glob(pat, recursive=True)):
            if os.path.isfile(f):
                return f
    return None


def ruta(sufijo, ext):
    return os.path.join(SALIDA, "%s_%s%s" % (NOMBRE, sufijo, ext))


def masterizar(src, dst):
    if not shutil.which("ffmpeg"):
        os.replace(src, dst)
        return
    filtro = ("highpass=f=35,"
              "equalizer=f=200:width_type=o:width=1.2:g=-1.5,"
              "acompressor=threshold=0.09:ratio=2.8:attack=12:release=220:makeup=2,"
              "loudnorm=I=-14:TP=-1:LRA=9")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", src, "-af", filtro,
                    "-ar", "44100", dst], stdin=NULO)
    os.remove(src)


def generar():
    os.makedirs(SALIDA, exist_ok=True)
    sf2 = buscar_sf2()
    for modo, suf in (("inst", "instrumental"), ("click", "click")):
        midi = ruta(suf, ".mid")
        with open(midi, "wb") as f:
            f.write(construir_midi(modo))
        print("MIDI listo: %s" % midi)
    if not sf2:
        print("No encontré un soundfont .sf2. Pon uno en esta carpeta o define SF2=/ruta/tuyo.sf2")
        print("Los archivos .mid ya están creados; puedes abrirlos con cualquier reproductor MIDI.")
        return True
    if not shutil.which("fluidsynth"):
        print("Falta fluidsynth:  pkg install fluidsynth")
        return True
    raw = os.path.join(SALIDA, "_raw.wav")
    r = subprocess.run(["fluidsynth", "-ni", "-F", raw, "-r", "44100", "-g", "1.0",
                        sf2, ruta("instrumental", ".mid")], stdin=NULO, capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(raw):
        print("fluidsynth falló:", (r.stderr or r.stdout)[-400:])
        return False
    masterizar(raw, ruta("instrumental", ".wav"))
    print("Audio listo: %s" % ruta("instrumental", ".wav"))
    return True


# ======================= EFECTOS DE VOZ (ffmpeg) =======================
def mezclar(voz_entrada):
    """Aplica efectos a la voz (eco corto, doble capa tipo chorus, compresión) y la mezcla
    con el instrumental. Crea freestyle_final.mp3 (canción) y freestyle_voz.mp3 (solo voz)."""
    if not shutil.which("ffmpeg"):
        print("Falta ffmpeg:  pkg install ffmpeg")
        return False
    inst = ruta("instrumental", ".wav")
    if not os.path.exists(inst):
        print("Primero genera el instrumental:  python3 freestyle.py --generar")
        return False
    if not os.path.exists(voz_entrada):
        print("No encuentro el archivo de voz: %s" % voz_entrada)
        return False
    fx_voz = ("highpass=f=100,lowpass=f=12000,"
              "chorus=0.5:0.9:50|60|40:0.4|0.3|0.3:0.25|0.4|0.3:2|2.3|1.3,"
              "aecho=0.8:0.85:35:0.22,"
              "acompressor=threshold=0.08:ratio=3:attack=8:release=200:makeup=2.5,"
              "loudnorm=I=-15:TP=-1.5:LRA=8")
    voz_mp3 = ruta("voz", ".mp3")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", voz_entrada, "-af", fx_voz,
                    "-ar", "44100", "-b:a", "256k", voz_mp3], stdin=NULO)
    filtro = ("[1:a]volume=1.35,aformat=channel_layouts=stereo[v];"
              "[0:a]aformat=channel_layouts=stereo[b];"
              "[b][v]amix=inputs=2:duration=first:dropout_transition=0,"
              "loudnorm=I=-14:TP=-1:LRA=9[m]")
    final_mp3 = ruta("final", ".mp3")
    r = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", inst, "-i", voz_mp3,
                        "-filter_complex", filtro, "-map", "[m]", "-ar", "44100", "-ac", "2",
                        "-b:a", "320k", final_mp3], stdin=NULO, capture_output=True, text=True)
    if r.returncode != 0:
        print("La mezcla falló:", r.stderr[-400:])
        return False
    print("Listo: %s (canción) y %s (solo voz con efectos)" % (final_mp3, voz_mp3))
    return True


# ======================= TIEMPOS Y LETRA EN TEXTO =======================
def mmss(s):
    s = max(0, s)
    return "%d:%02d" % (int(s) // 60, int(s) % 60)


def tiempos():
    t = 0.0
    for nombre, nb, _ in SECCIONES:
        dur = nb * 4 * BEAT
        print("%s  %-18s %d compases" % (mmss(t), nombre, nb))
        t += dur
    print("%s  FIN  (duración total aprox.)" % mmss(t))


def letra_con_tiempos():
    """LETRA y SECCIONES están en el mismo orden de aparición en la canción
    (Intro e Interludio son instrumentales y no tienen entrada en LETRA), así
    que se recorren juntas en paralelo en vez de buscar por nombre."""
    inicios_sec = []
    t = 0.0
    for nombre, nb, _ in SECCIONES:
        inicios_sec.append((nombre, t, nb * 4 * BEAT))
        t += nb * 4 * BEAT
    cantadas = [(n, ini, dur) for n, ini, dur in inicios_sec if n not in ("Intro", "Interludio")]
    for (etiqueta, lineas), (nombre_real, ini_sec, dur) in zip(LETRA, cantadas):
        print("\n[%s] (%s)" % (etiqueta, mmss(ini_sec)))
        for i, linea in enumerate(lineas):
            ts = ini_sec + dur * i / max(1, len(lineas))
            print("  %s  %s" % (mmss(ts), linea))


# ======================= PRINCIPAL =======================
def main():
    a = sys.argv[1:]
    if "--tiempos" in a:
        tiempos()
        return
    if "--letra" in a:
        letra_con_tiempos()
        return
    if "--mezclar" in a:
        idx = a.index("--mezclar")
        if idx + 1 >= len(a):
            print("Uso:  python3 freestyle.py --mezclar mi_voz.m4a")
            return
        mezclar(a[idx + 1])
        return
    if "--generar" in a or not os.path.exists(ruta("instrumental", ".wav")):
        if not generar():
            sys.exit(1)
        return
    print(__doc__)


if __name__ == "__main__":
    main()
