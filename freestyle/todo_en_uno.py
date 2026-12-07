import os, subprocess, threading, wave, math
import numpy as np
from textual.app import App, ComposeResult
from textual.widgets import Button, Static, Header, Footer, Log
from textual.containers import Horizontal
BPM=88
BEAT_FILE="beat_todo_en_uno.wav"
TOMA_FILE="toma.wav"
FINAL_FILE="freestyle_final.wav"
LETRA="""Sin estudio, sin cabina, solo yo y mi pantalla rota
Desde Termux yo compongo, sin estudio, sin dinero
No tengo micro de estudio, tengo el celu y mi talento
Y si suena bien mi tema, es porque le meto el alma
En Pasto yo naci, con el Galeras de frente
Y mi voz es mi fusil, mi letra es mi gente
No necesito cabina, mi cuarto es mi estudio
Con Termux en la mano, yo mismo me produzco"""
MELODIA=[220.0,261.63,329.63,261.63,174.61,220.0,196.0,164.81,196.0,246.94,261.63,329.63]
def generar_beat():
    if os.path.exists(BEAT_FILE): os.remove(BEAT_FILE)
    sr=44100; dur=60
    beat=np.zeros(int(sr*dur))
    spb=60/BPM
    for i, freq in enumerate(MELODIA):
        inicio=int(i*spb*sr)
        for n in range(int(0.9*spb*sr)):
            if inicio+n<len(beat):
                beat[inicio+n]+=math.sin(2*math.pi*freq*n/sr)*0.5*(1-n/(0.9*spb*sr))
                beat[inicio+n]+=math.sin(2*math.pi*freq*2*n/sr)*0.2*(1-n/(0.9*spb*sr))
    for i in range(int(dur/spb)):
        inicio=int(i*spb*sr)
        for n in range(int(0.15*sr)):
            if inicio+n<len(beat): beat[inicio+n]+=math.sin(2*math.pi*60*n/sr)*(1-n/(0.15*sr))*0.7
        if i%2==1:
            for n in range(int(0.05*sr)):
                if inicio+n<len(beat): beat[inicio+n]+=np.random.uniform(-0.15,0.15)
        if i%4==0:
            for n in range(int(0.4*sr)):
                if inicio+n<len(beat): beat[inicio+n]+=math.sin(2*math.pi*55*n/sr)*0.35*(1-n/(0.4*sr))
    beat=(beat/np.max(np.abs(beat))*0.9*32767).astype(np.int16)
    with wave.open(BEAT_FILE,'w') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(beat.tobytes())
def sonar():
    subprocess.run(["termux-media-player","stop"])
    subprocess.run(["termux-media-player","play",BEAT_FILE])
def parar():
    subprocess.run(["termux-media-player","stop"])
    subprocess.run(["termux-microphone-record","-q"])
class Consola(App):
    CSS="Screen{background:#111111;} Button{width:1fr;height:3;} #tele{height:12;background:#000000;color:#00ff00;text-align:center;} #estado{height:3;background:#222222;color:white;text-align:center;}"
    def compose(self)->ComposeResult:
        yield Header()
        yield Static("🎙️ TODO EN UNO - ARLES | 88 BPM | SONIDO ANDROID",id="estado")
        with Horizontal():
            yield Button("▶ PLAY BEAT",id="play",variant="primary")
            yield Button("● GRABAR TODO",id="grabar",variant="error")
            yield Button("⏹ STOP",id="stop",variant="warning")
        yield Static("Toca PLAY, ya tiene que sonar...",id="tele")
        with Horizontal():
            yield Button("🔊 PROBAR SONIDO",id="probar",variant="primary")
            yield Button("⏸ PAUSA",id="pausa")
            yield Button("🔄 REINICIAR",id="reiniciar")
        with Horizontal():
            yield Button("💾 MEZCLAR FINAL",id="mezclar",variant="success")
            yield Button("🔊 VOLUMEN MAX",id="vol")
        yield Log(id="log")
        yield Footer()
    def on_mount(self):
        generar_beat()
        self.lineas=LETRA.split("\n"); self.idx=0; self.pausado=True
        self.set_interval(2.2,self.avanzar_tele)
        self.query_one("#log").write_line("✅ Beat CON MELODIA listo.")
        self.query_one("#log").write_line("👉 Toca PLAY BEAT, ya usa el reproductor de Android.")
    def avanzar_tele(self):
        if self.pausado: return
        tele=self.query_one("#tele")
        fin=min(self.idx+3,len(self.lineas))
        tele.update("\n\n".join(self.lineas[self.idx:fin]))
        self.idx+=1
        if self.idx>=len(self.lineas): self.idx=0; self.pausado=True
    def on_button_pressed(self,event:Button.Pressed):
        log=self.query_one("#log"); b=event.button.id
        if b=="probar":
            log.write_line("🔊 Sonando prueba...")
            threading.Thread(target=sonar,daemon=True).start()
        elif b=="play":
            self.pausado=False; self.idx=0; log.write_line("▶ Beat + Melodia SONANDO")
            threading.Thread(target=sonar,daemon=True).start()
        elif b=="grabar":
            self.pausado=False; self.idx=0; log.write_line("● GRABANDO BEAT + VOZ...")
            threading.Thread(target=sonar,daemon=True).start()
            threading.Thread(target=lambda: subprocess.run(["termux-microphone-record","-f",TOMA_FILE]),daemon=True).start()
        elif b=="stop":
            parar(); self.pausado=True; log.write_line("⏹ Parado")
        elif b=="pausa":
            self.pausado=not self.pausado; log.write_line("⏸ Pausa" if self.pausado else "▶ Sigue")
        elif b=="reiniciar":
            self.idx=0; self.pausado=True; self.query_one("#tele").update("Listo de nuevo..."); log.write_line("🔄 Reiniciado")
        elif b=="vol":
            subprocess.run(["termux-volume","media","15"]); log.write_line("🔊 Volumen al maximo")
        elif b=="mezclar":
            log.write_line("💾 Mezclando...")
            if os.path.exists(TOMA_FILE):
                subprocess.run(["ffmpeg","-y","-i",BEAT_FILE,"-i",TOMA_FILE,"-filter_complex","[0:a][1:a]amix=inputs=2:duration=first",FINAL_FILE])
                log.write_line(f"✅ Final: {FINAL_FILE}")
            else: log.write_line("⚠️ Graba primero.")
if __name__=="__main__": Consola().run()
