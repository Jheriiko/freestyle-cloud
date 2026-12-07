#!/data/data/com.termux/files/usr/bin/bash
set -e

echo "[1/4] Instalando dependencias ligeras en Termux..."
pkg update -y >/dev/null 2>&1 || true
pkg install -y python python-pillow curl >/dev/null 2>&1
pip install -q --upgrade requests gradio_client rich

mkdir -p "$HOME/.local/bin" "/sdcard/Download/Hunyuan3D"

echo "[2/4] Creando cliente CLI hy3d..."
cat << 'PY' > "$HOME/.local/bin/hy3d"
#!/usr/bin/env python3
import argparse
import base64
import json
import os
import sys
import time
from pathlib import Path
import requests
from rich.console import Console
from rich.panel import Panel

console = Console()
OUT_DIR = Path("/sdcard/Download/Hunyuan3D")
OUT_DIR.mkdir(parents=True, exist_ok=True)

def encode_image_b64(img_path: Path) -> str:
    ext = img_path.suffix.lower().lstrip(".") or "png"
    if ext == "jpg":
        ext = "jpeg"
    raw = base64.b64encode(img_path.read_bytes()).decode("utf-8")
    return f"data:image/{ext};base64,{raw}"

def run_selfhosted_api(args, img_path: Path):
    url = args.url.rstrip("/") + "/generate"
    payload = {
        "image": encode_image_b64(img_path),
        "remove_background": not args.keep_bg,
        "texture": args.texture,
        "seed": args.seed,
        "octree_resolution": args.res,
        "num_inference_steps": args.steps,
        "guidance_scale": args.guidance
    }
    console.print(f"[cyan]Enviando a API Hunyuan3D-2/2.1:[/cyan] {url}")
    t0 = time.time()
    r = requests.post(url, json=payload, timeout=600)
    if r.status_code != 200:
        console.print(f"[red]Error HTTP {r.status_code}:[/red] {r.text[:400]}")
        sys.exit(1)

    out_file = OUT_DIR / f"{img_path.stem}_hy3d_{int(time.time())}.glb"
    ct = r.headers.get("content-type", "")
    if "application/json" in ct:
        data = r.json()
        b64_mesh = data.get("mesh") or data.get("glb") or data.get("data")
        if not b64_mesh:
            console.print(f"[yellow]Respuesta JSON inesperada:[/yellow] {str(data)[:300]}")
            sys.exit(1)
        if "," in b64_mesh:
            b64_mesh = b64_mesh.split(",", 1)[1]
        out_file.write_bytes(base64.b64decode(b64_mesh))
    else:
        out_file.write_bytes(r.content)

    console.print(f"[green][OK] Modelo 3D guardado en ({time.time()-t0:.1f}s):[/green] {out_file}")

def run_hf_space(args, img_path: Path):
    from gradio_client import Client, handle_file
    token = args.token or os.environ.get("HF_TOKEN")
    space = args.space
    console.print(f"[cyan]Conectando a Hugging Face Space:[/cyan] {space}")
    client = Client(space, hf_token=token) if token else Client(space)

    if args.inspect:
        console.print(client.view_api(return_format="str"))
        return

    t0 = time.time()
    # Llamada estándar al endpoint de generación de forma en el Space oficial
    result = client.predict(
        caption="",
        image=handle_file(str(img_path)),
        mv_image_front=None,
        mv_image_back=None,
        mv_image_left=None,
        mv_image_right=None,
        steps=args.steps,
        guidance_scale=args.guidance,
        seed=args.seed,
        octree_resolution=args.res,
        check_box_rembg=not args.keep_bg,
        num_chunks=8000,
        randomize_seed=False,
        api_name="/shape_generation"
    )
    console.print(f"[green][OK] Respuesta recibida en {time.time()-t0:.1f}s[/green]")
    # Copiar archivo resultante si viene ruta local temporal de gradio_client
    saved = False
    items = result if isinstance(result, (list, tuple)) else [result]
    for idx, item in enumerate(items):
        candidate = item.get("value") if isinstance(item, dict) else item
        if isinstance(candidate, str) and os.path.exists(candidate):
            ext = Path(candidate).suffix or ".glb"
            dest = OUT_DIR / f"{img_path.stem}_hf_{idx}{ext}"
            dest.write_bytes(Path(candidate).read_bytes())
            console.print(f"[green]Archivo guardado:[/green] {dest}")
            saved = True
    if not saved:
        console.print(f"[yellow]Salida cruda del Space:[/yellow] {result}")

def main():
    p = argparse.ArgumentParser(prog="hy3d", description="CLI en Termux para Hunyuan3D (2.0 / 2.1)")
    p.add_argument("image", nargs="?", help="Ruta de la imagen de entrada (.png / .jpg)")
    p.add_argument("--backend", choices=["hf", "api"], default="hf", help="hf = Space Hugging Face | api = servidor api_server.py")
    p.add_argument("--url", default=os.environ.get("HY3D_API_URL", "http://127.0.0.1:8080"), help="URL base para --backend api")
    p.add_argument("--space", default="tencent/Hunyuan3D-2", help="ID del Space en Hugging Face")
    p.add_argument("--token", default=None, help="HF_TOKEN opcional para mayor cuota en Hugging Face")
    p.add_argument("--texture", action="store_true", help="Activar síntesis de textura (requiere GPU con Paint en --backend api)")
    p.add_argument("--res", type=int, default=256, help="Resolución octree (128, 256, 384)")
    p.add_argument("--steps", type=int, default=5, help="Pasos de inferencia (5 en Turbo, 30-50 en Standard)")
    p.add_argument("--guidance", type=float, default=5.0, help="Guidance scale")
    p.add_argument("--seed", type=int, default=1234, help="Semilla aleatoria")
    p.add_argument("--keep-bg", action="store_true", help="No remover el fondo automáticamente")
    p.add_argument("--inspect", action="store_true", help="Inspeccionar endpoints reales del Space HF")
    args = p.parse_args()

    console.print(Panel.fit("[bold cyan]Hunyuan3D CLI — Termux Studio[/bold cyan]"))
    if args.inspect:
        run_hf_space(args, Path("dummy.png"))
        return

    if not args.image:
        p.print_help()
        sys.exit(1)

    img_path = Path(args.image).expanduser().resolve()
    if not img_path.exists():
        console.print(f"[red]No existe la imagen:[/red] {img_path}")
        sys.exit(1)

    if args.backend == "api":
        run_selfhosted_api(args, img_path)
    else:
        run_hf_space(args, img_path)

if __name__ == "__main__":
    main()
PY

chmod +x "$HOME/.local/bin/hy3d"

echo "[3/4] Asegurando PATH en ~/.bashrc..."
grep -qxF 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc" || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
export PATH="$HOME/.local/bin:$PATH"

echo "[4/4] Verificando instalación..."
hy3d --help | head -n 15
