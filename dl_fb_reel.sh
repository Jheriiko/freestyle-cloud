#!/data/data/com.termux/files/usr/bin/bash
set -e

URL="${1:-https://www.facebook.com/share/r/1Hssp6qFJL/}"
OUT_DIR="/sdcard/Download"
mkdir -p "$OUT_DIR"

echo "Preparando yt-dlp y ffmpeg..."
pkg install -y python ffmpeg >/dev/null 2>&1 || true
pip install -U yt-dlp >/dev/null 2>&1

echo "Descargando Reel..."
yt-dlp \
  --no-warnings \
  --merge-output-format mp4 \
  -o "$OUT_DIR/fb_reel_%(id)s.%(ext)s" \
  "$URL"

ls -lh "$OUT_DIR"/fb_reel_* 2>/dev/null || ls -lh "$OUT_DIR" | tail -n 5
