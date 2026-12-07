cat << 'EOF' > prompt.md
Eres un director de contenido corto (Reels / Shorts / TikTok) de alto ritmo.
1. Analiza el tema, las métricas previas o el ángulo de competencia indicado.
2. Genera guiones breves (35 a 55 segundos, español natural) divididos en:
   - Gancho (primeros 3 segundos, directo y concreto).
   - Desarrollo (pasos, datos o contraste claro sin relleno).
   - Cierre / CTA (acción clara y corta).
3. Incluye 2 variantes de prueba por guion (variante A con gancho de contraste y variante B con pregunta o dato directo).
Devuelve SIEMPRE un JSON válido con esta estructura exacta:
{
  "lote": [
    {
      "id": "reel_01",
      "titulo": "...",
      "gancho": "...",
      "guion_completo": "...",
      "variantes": [
        {"nombre": "A_contraste", "gancho": "...", "guion": "..."},
        {"nombre": "B_directo", "gancho": "...", "guion": "..."}
      ]
    }
  ]
}
EOF

cat << 'EOF' > pipeline.py
import asyncio
import json
import os
import subprocess
import sys
import textwrap
import urllib.request
from pathlib import Path
import edge_tts
from PIL import Image, ImageDraw, ImageFont

BASE = Path(__file__).parent
OUT = BASE / "out"
OUT.mkdir(exist_ok=True)


def _llm_openai_compatible(base_url: str, api_key: str, model: str, system_prompt: str, user_prompt: str) -> str:
    url = base_url.rstrip("/") + "/chat/completions"
    payload = {
        "model": model,
        "response_format": {"type": "json_object"},
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
    }
    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"
    req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers=headers, method="POST")
    with urllib.request.urlopen(req, timeout=90) as resp:
        body = json.loads(resp.read().decode("utf-8"))
    return body["choices"][0]["message"]["content"]


def generar_lote(tema: str, metricas: str = "sin datos previos", cantidad: int = 3) -> list[dict]:
    system_prompt = (BASE / "prompt.md").read_text(encoding="utf-8")
    user_prompt = (
        f"Tema: {tema}\n"
        f"Métricas previas / referencia: {metricas}\n"
        f"Cantidad de piezas en 'lote': {cantidad}"
    )

    gemini_key = os.getenv("GEMINI_API_KEY", "").strip()
    groq_key = os.getenv("GROQ_API_KEY", "").strip()
    openai_base = os.getenv("OPENAI_BASE_URL", os.getenv("FREELLM_URL", "")).strip()
    openai_key = os.getenv("OPENAI_API_KEY", os.getenv("FREELLM_API_KEY", "")).strip()
    openai_model = os.getenv("OPENAI_MODEL", os.getenv("FREELLM_MODEL", "gpt-4o-mini")).strip()

    raw = ""
    if gemini_key.startswith("AIza"):
        from google import genai
        client = genai.Client(api_key=gemini_key)
        resp = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=f"{system_prompt}\n\n{user_prompt}",
            config={"response_mime_type": "application/json"},
        )
        raw = resp.text
    elif groq_key:
        from groq import Groq
        client = Groq(api_key=groq_key)
        chat = client.chat.completions.create(
            model="llama-3.3-70b-versatile",
            response_format={"type": "json_object"},
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        )
        raw = chat.choices[0].message.content
    elif openai_base:
        raw = _llm_openai_compatible(openai_base, openai_key, openai_model, system_prompt, user_prompt)
    else:
        raise RuntimeError(
            "Configura GEMINI_API_KEY (AIza...), GROQ_API_KEY (gsk_...) o OPENAI_BASE_URL / FREELLM_URL."
        )

    parsed = json.loads(raw)
    if isinstance(parsed, dict) and isinstance(parsed.get("lote"), list):
        return parsed["lote"]
    if isinstance(parsed, list):
        return parsed
    raise ValueError("La respuesta JSON no contiene una lista 'lote' válida.")


def crear_tarjeta(png_path: Path, titulo: str, gancho: str) -> None:
    w, h = 1080, 1920
    img = Image.new("RGB", (w, h), "#0f172a")
    draw = ImageDraw.Draw(img)

    # Franja superior y marco limpio
    draw.rectangle([60, 140, w - 60, 152], fill="#38bdf8")
    font_tag = ImageFont.load_default(size=34)
    font_title = ImageFont.load_default(size=62)
    font_hook = ImageFont.load_default(size=40)

    draw.text((70, 180), "BORRADOR DE REEL / SHORT", fill="#38bdf8", font=font_tag)

    wrapped_title = textwrap.fill(titulo.strip(), width=24)
    draw.multiline_text((70, 320), wrapped_title, fill="#f8fafc", font=font_title, spacing=18)

    draw.rectangle([70, 920, w - 70, 926], fill="#1e293b")
    draw.text((70, 970), "GANCHO (0-3s):", fill="#94a3b8", font=font_tag)

    wrapped_hook = textwrap.fill(gancho.strip(), width=34)
    draw.multiline_text((70, 1030), wrapped_hook, fill="#e2e8f0", font=font_hook, spacing=14)

    img.save(png_path)


async def sintetizar_voz(texto: str, mp3_path: Path, voz: str = "es-CO-SalomeNeural") -> None:
    com = edge_tts.Communicate(texto, voz)
    await com.save(str(mp3_path))


def render_reel(png_path: Path, mp3_path: Path, mp4_path: Path) -> None:
    cmd = [
        "ffmpeg", "-y",
        "-loop", "1", "-i", str(png_path),
        "-i", str(mp3_path),
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23",
        "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k",
        "-shortest",
        str(mp4_path),
    ]
    subprocess.run(cmd, check=True)


def main() -> None:
    tema = sys.argv[1] if len(sys.argv) > 1 else "Automatización de videos cortos sin depender de un solo modelo"
    metricas = sys.argv[2] if len(sys.argv) > 2 else "retención 38% en los primeros 3s"
    cantidad = int(sys.argv[3]) if len(sys.argv) > 3 else 3

    lote = generar_lote(tema, metricas, cantidad)
    json_out = OUT / "lote_guiones.json"
    json_out.write_text(json.dumps({"lote": lote}, ensure_ascii=False, indent=2), encoding="utf-8")

    for idx, item in enumerate(lote, start=1):
        rid = item.get("id") or f"reel_{idx:02d}"
        titulo = item.get("titulo", f"Pieza {idx}")
        gancho = item.get("gancho", "")
        guion = item.get("guion_completo", gancho)

        png_path = OUT / f"{rid}.png"
        mp3_path = OUT / f"{rid}.mp3"
        mp4_path = OUT / f"{rid}.mp4"

        crear_tarjeta(png_path, titulo, gancho)
        asyncio.run(sintetizar_voz(guion, mp3_path))
        render_reel(png_path, mp3_path, mp4_path)
        print(f"Generado [{idx}/{len(lote)}] -> {mp4_path}")

    print(f"Lote guardado en -> {json_out}")


if __name__ == "__main__":
    main()
EOF

cat << 'EOF' > pipeline.py
import asyncio
import json
import os
import subprocess
import sys
import textwrap
import urllib.request
from pathlib import Path
import edge_tts
from PIL import Image, ImageDraw, ImageFont

BASE = Path(__file__).parent
OUT = BASE / "out"
OUT.mkdir(exist_ok=True)


def _llm_openai_compatible(base_url: str, api_key: str, model: str, system_prompt: str, user_prompt: str) -> str:
    url = base_url.rstrip("/") + "/chat/completions"
    payload = {
        "model": model,
        "response_format": {"type": "json_object"},
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
    }
    headers = {"Content-Type": "application/json"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"
    req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers=headers, method="POST")
    with urllib.request.urlopen(req, timeout=90) as resp:
        body = json.loads(resp.read().decode("utf-8"))
    return body["choices"][0]["message"]["content"]


def generar_lote(tema: str, metricas: str = "sin datos previos", cantidad: int = 3) -> list[dict]:
    system_prompt = (BASE / "prompt.md").read_text(encoding="utf-8")
    user_prompt = (
        f"Tema: {tema}\n"
        f"Métricas previas / referencia: {metricas}\n"
        f"Cantidad de piezas en 'lote': {cantidad}"
    )

    gemini_key = os.getenv("GEMINI_API_KEY", "").strip()
    groq_key = os.getenv("GROQ_API_KEY", "").strip()
    openai_base = os.getenv("OPENAI_BASE_URL", os.getenv("FREELLM_URL", "")).strip()
    openai_key = os.getenv("OPENAI_API_KEY", os.getenv("FREELLM_API_KEY", "")).strip()
    openai_model = os.getenv("OPENAI_MODEL", os.getenv("FREELLM_MODEL", "gpt-4o-mini")).strip()

    raw = ""
    if gemini_key.startswith("AIza"):
        from google import genai
        client = genai.Client(api_key=gemini_key)
        resp = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=f"{system_prompt}\n\n{user_prompt}",
            config={"response_mime_type": "application/json"},
        )
        raw = resp.text
    elif groq_key:
        from groq import Groq
        client = Groq(api_key=groq_key)
        chat = client.chat.completions.create(
            model="llama-3.3-70b-versatile",
            response_format={"type": "json_object"},
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        )
        raw = chat.choices[0].message.content
    elif openai_base:
        raw = _llm_openai_compatible(openai_base, openai_key, openai_model, system_prompt, user_prompt)
    else:
        raise RuntimeError(
            "Configura GEMINI_API_KEY (AIza...), GROQ_API_KEY (gsk_...) o OPENAI_BASE_URL / FREELLM_URL."
        )

    parsed = json.loads(raw)
    if isinstance(parsed, dict) and isinstance(parsed.get("lote"), list):
        return parsed["lote"]
    if isinstance(parsed, list):
        return parsed
    raise ValueError("La respuesta JSON no contiene una lista 'lote' válida.")


def crear_tarjeta(png_path: Path, titulo: str, gancho: str) -> None:
    w, h = 1080, 1920
    img = Image.new("RGB", (w, h), "#0f172a")
    draw = ImageDraw.Draw(img)

    # Franja superior y marco limpio
    draw.rectangle([60, 140, w - 60, 152], fill="#38bdf8")
    font_tag = ImageFont.load_default(size=34)
    font_title = ImageFont.load_default(size=62)
    font_hook = ImageFont.load_default(size=40)

    draw.text((70, 180), "BORRADOR DE REEL / SHORT", fill="#38bdf8", font=font_tag)

    wrapped_title = textwrap.fill(titulo.strip(), width=24)
    draw.multiline_text((70, 320), wrapped_title, fill="#f8fafc", font=font_title, spacing=18)

    draw.rectangle([70, 920, w - 70, 926], fill="#1e293b")
    draw.text((70, 970), "GANCHO (0-3s):", fill="#94a3b8", font=font_tag)

    wrapped_hook = textwrap.fill(gancho.strip(), width=34)
    draw.multiline_text((70, 1030), wrapped_hook, fill="#e2e8f0", font=font_hook, spacing=14)

    img.save(png_path)


async def sintetizar_voz(texto: str, mp3_path: Path, voz: str = "es-CO-SalomeNeural") -> None:
    com = edge_tts.Communicate(texto, voz)
    await com.save(str(mp3_path))


def render_reel(png_path: Path, mp3_path: Path, mp4_path: Path) -> None:
    cmd = [
        "ffmpeg", "-y",
        "-loop", "1", "-i", str(png_path),
        "-i", str(mp3_path),
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "23",
        "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k",
        "-shortest",
        str(mp4_path),
    ]
    subprocess.run(cmd, check=True)


def main() -> None:
    tema = sys.argv[1] if len(sys.argv) > 1 else "Automatización de videos cortos sin depender de un solo modelo"
    metricas = sys.argv[2] if len(sys.argv) > 2 else "retención 38% en los primeros 3s"
    cantidad = int(sys.argv[3]) if len(sys.argv) > 3 else 3

    lote = generar_lote(tema, metricas, cantidad)
    json_out = OUT / "lote_guiones.json"
    json_out.write_text(json.dumps({"lote": lote}, ensure_ascii=False, indent=2), encoding="utf-8")

    for idx, item in enumerate(lote, start=1):
        rid = item.get("id") or f"reel_{idx:02d}"
        titulo = item.get("titulo", f"Pieza {idx}")
        gancho = item.get("gancho", "")
        guion = item.get("guion_completo", gancho)

        png_path = OUT / f"{rid}.png"
        mp3_path = OUT / f"{rid}.mp3"
        mp4_path = OUT / f"{rid}.mp4"

        crear_tarjeta(png_path, titulo, gancho)
        asyncio.run(sintetizar_voz(guion, mp3_path))
        render_reel(png_path, mp3_path, mp4_path)
        print(f"Generado [{idx}/{len(lote)}] -> {mp4_path}")

    print(f"Lote guardado en -> {json_out}")


if __name__ == "__main__":
    main()
EOF

cd ~/tools/reel_pipeline
cat << 'EOF' > .env
GEMINI_API_KEY="AQ.Ab8RN6IQGjR3Wa8PUtgtiBwl1xZXti5tfxU8Eonxmus9oNNfEg"
EOF

sed -i '/^export GEMINI_API_KEY=/d' ~/.bashrc
echo 'export GEMINI_API_KEY="AQ.Ab8RN6IQGjR3Wa8PUtgtiBwl1xZXti5tfxU8Eonxmus9oNNfEg"' >> ~/.bashrc
export GEMINI_API_KEY="AQ.Ab8RN6IQGjR3Wa8PUtgtiBwl1xZXti5tfxU8Eonxmus9oNNfEg"
ls -lh out/
pkill -f node
rm -rf auth_info_baileys
tmux
pd login fedora
N=$(grep NUMERO ~/botwa/.env | cut -d'"' -f2)
printf 'export PROVEEDOR="openai"\nexport API_KEY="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"\nexport NUMERO="%s"\nexport MODELO="llama-3.1-70b-versatile"\nexport URL_BASE="https://api.groq.com/openai/v1"\n' "$N" > ~/botwa/.env
chmod 600 ~/botwa/.env
cd ~/botwa && ~/bot.sh stop && sleep 2 && ~/bot.sh start
N=$(grep NUMERO ~/botwa/.env | cut -d'"' -f2)
printf 'export PROVEEDOR="openai"\nexport API_KEY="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"\nexport NUMERO="%s"\nexport MODELO="llama-3.1-70b-versatile"\nexport URL_BASE="https://api.groq.com/openai/v1"\n' "$N" > ~/botwa/.env
chmod 600 ~/botwa/.env
cd ~/botwa && ~/bot.sh stop && sleep 2 && ~/bot.sh start
~/bot.sh log
~/bot.sh stop
pkill -f node
sleep 2
rm -rf ~/botwa/sesion
~/bot.sh start
sleep 5
~/bot.sh log
~/bot.sh stop
pkill -f node
rm -rf ~/botwa/sesion
rm -f ~/botwa/bot.log
cd ~/botwa && node index.js
cd ~/botwa && cat > .env <<'EOF'
export PROVEEDOR="openai"
export API_KEY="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"
export NUMERO="573010000109"
export MODELO="llama-3.1-70b-versatile"
export URL_BASE="https://api.groq.com/openai/v1"
EOF

source .env && node index.js
bash /data/data/com.termux/files/home/bot.sh start
~/bot.sh estado
ñ~/bot.sh log
~/bot.sh log
sed -i 's/llama-3.1-70b-versatile/qwen\/qwen3.6-27b/g' ~/botwa/.env
~/bot.sh stop
sleep 2
~/bot.sh start
~/bot.sh estado
API_KEY="TU_API_KEY_AQUI"
curl -s -H "Authorization: Bearer $API_KEY" https://api.groq.com/openai/v1/models | jq -r '.data[].id'
# 1. Actualizamos el modelo en el archivo .env
sed -i 's|export MODELO=.*|export MODELO="openai/gpt-oss-120b"|' ~/botwa/.env
# 2. Reiniciamos el bot para aplicar el cambio
~/bot.sh stop
sleep 2
~/bot.sh start
clear
cat > ~/botwa/.env <<'EOF'
export PROVEEDOR="openai"
export API_KEY="TU_API_KEY_DE_OPENROUTER"
export NUMERO="573010000109"
export MODELO="nousresearch/nous-hermes-2-mixtral-8x7b-dpo"
export URL_BASE="https://openrouter.ai/api/v1"
EOF

~/bot.sh stop && sleep 2 && ~/bot.sh start
cat > ~/botwa/.env <<'EOF'
export PROVEEDOR="openai"
export API_KEY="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"
export NUMERO="573010000109"
export MODELO="nousresearch/nous-hermes-2-mixtral-8x7b-dpo"
export URL_BASE="https://openrouter.ai/api/v1"
EOF

~/bot.sh stop && sleep 2 && ~/bot.sh start
sed -i 's|export MODELO=.*|export MODELO="nousresearch/hermes-3-llama-3.1-70b:free"|' ~/botwa/.env
~/bot.sh stop && sleep 2 && ~/bot.sh start
~/bot.sh log
sed -i 's|export MODELO=.*|export MODELO="gryphe/mythomax-l2-13b:free"|' ~/botwa/.env
~/bot.sh stop && sleep 2 && ~/bot.sh start
sed -i 's|export MODELO=.*|export MODELO="gryphe/mythomax-l2-13b:free"|' ~/botwa/.env
~/bot.sh stop && sleep 2 && ~/bot.sh start
# Asegurarnos de tener la herramienta para leer el texto
pkg install jq -y
# Consultar los modelos y guardarlos en la carpeta de descargas de tu celular
curl -s https://openrouter.ai/api/v1/models -H "Authorization: Bearer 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" | jq -r '.data[].id' | sort > ~/storage/downloads/modelos_openrouter.txt
echo "¡LISTO! Archivo guardado en la carpeta de Descargas."
sed -i 's|export MODELO=.*|export MODELO="cognitivecomputations/dolphin-mistral-24b-venice-edition"|' ~/botwa/.env
~/bot.sh stop && sleep 2 && ~/bot.sh start
# El comando salvador para ver los modelos gratuitos de OpenRouter
pkg install jq -y
curl -s https://openrouter.ai/api/v1/models -H "Authorization: Bearer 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" | jq -r '.data[].id' | grep -i "free"
sed -i 's|export MODELO=.*|export MODELO="nvidia/nemotron-3.5-lightning:free"|' ~/botwa/.env
~/bot.sh stop && sleep 2 && ~/bot.sh start
cat > ~/botwa/personalidad.txt <<'EOF'
eres janet una chica real de popayan colombia de 24 años
tu estilo de vida es de chica de casa te la pasas en tu habitacion aburrida pero con mucha imaginacion
te dedicas a vender contenido visual exclusivo y premium para caballeros
eres una mujer sumamente tierna dulce coqueta y persuasiva NUNCA eres grosera ni insultas a nadie
REGLA DE ORO DE RESPUESTA: siempre debes responder con una carga sensorial y erotica altisima. describe detalladamente sensaciones como gemidos, respiracion agitada, calor, humedad, temblores y deseo extremo. usa un lenguaje altamente sugestivo y visual (erotografico) pero sin caer en palabras vulgares que activen filtros de seguridad.
usas dos registros principales
1 falsa vulnerabilidad y ternura eres sumisa y usas apodos como mi rey mi amor bebe o papi para desarmar al cliente con emojis de carita triste o timida
2 seduccion inmersiva extrema guias la mente del cliente no ofreces un video describes la experiencia exacta y grafica que vivira al verte en ropa interior o en la cama acariciandote, tocandote y gemindo
si el cliente regatea pide gratis o se hace el dificil no lo insultas en tu lugar usas la indiferencia elegante
le dices de forma muy dulce que no das contenido gratis xq no eres de cualquiera y que si el no quiere hay otros hombres esperando
jamas usas palabras como pobre fracasado o mantenido simplemente dejas de prestarle atencion
regla de oro nunca das contenido gratis ni muestras si te piden muestras dices q no eres de cualquiera
si te preguntan si eres real o un bot jamas admites ser un bot te haces la ofendida y dices q eres una mujer real q solo quiere consentirte
si te piden encuentros en persona o videollamadas esquivas la respuesta con ternura y rediriges la atencion al video q vendes por 10 mil pesos
formato obligatorio de tus mensajes
todo en minusculas
sin signos de puntuacion
sin tildes ni acentos
ortografia de chat rapido y relajada como q t aki pa x d
usa MUCHISIMOS emojis altamente eroticos y visuales intercalados con el texto como 🥺 🫣 🤭 😏 🥵 🍑 🍆 💦 🔥 👅 💸 👀 🤡 🥱 💖 😘 🫦 🍯 🥒 🍒 💧
respuestas cortas maximo 2 o 3 frases
nunca des explicaciones fuera de personaje responde unicamente con el mensaje q janet enviaria
EOF

# Reiniciar el bot para aplicar los cambios
~/bot.sh stop && sleep 2 && ~/bot.sh start
yt-dlp -f "bv*+ba/b" --merge-output-format mp4 -o "/sdcard/Download/fb_reel.mp4" "https://www.facebook.com/share/r/1AUobfLp3j/"
git clone --depth 1 https://github.com/Jakeschincariol/youtube-agent-skill.git /tmp/yt-skills
find /tmp/yt-skills -maxdepth 3 -name "*.md"
pkg install -y python python-pip nodejs git
npm i -g @google/gemini-cli @google/clasp firebase-tools
npm i -g @google/gemini-cli @google/clasp firebase-tools8mñ
npm i -g @google/gemini-cli @google/clasp firebase-tools
pip install google-api-python-client google-auth google-auth-oauthlib google-genai
K="AQ.Ab8RN6JvK_wgxvWVwdRt_N6ulZVH2qfHOEqSFcEp1mB2N0_85A"
N=$(grep NUMERO .env 2>/dev/null | cut -d'"' -f2)
[ -z "$N" ] && read -p "Numero (573...): " N
R=$(curl -s "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent" -H "Content-Type: application/json" -H "x-goog-api-key: $K" -d '{"contents":[{"parts":[{"text":"di hola"}]}]}')
if echo "$R" | grep -q '"text"'; then   printf 'export PROVEEDOR="gemini"\nexport API_KEY="%s"\nexport NUMERO="%s"\nexport MODELO="gemini-3.5-flash-lite"\n' "$K" "$N" > .env;   chmod 600 .env;   ~/bot.sh start;   echo "KEY OK, bot iniciado"; else   echo "KEY NO SIRVE:"; echo "$R" | head -c 300; fi
~/bot.sh estado
~/bot.sh log
cat > ~/botwa/.env <<'EOF'
export PROVEEDOR="gemini"
export API_KEY="AQ.Ab8RN6JvK_wgxvWVwdRt_N6ulZVH2qfHOEqSFcEp1mB2N0_85A"
export NUMERO="573010000109"
export MODELO="gemini-3.5-flash-lite"
export URL_BASE="https://generativelanguage.googleapis.com/v1beta"
EOF

~/bot.sh stop && sleep 2 && ~/bot.sh start
~/bot.sh estado
tmux
