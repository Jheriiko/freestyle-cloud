cd ~/wind-of-soltia-apk || exit 1
OUT=/sdcard/Download

instalar() {
  [ -f "$OUT/game.js" ] || { echo "Falta game.js en Descargas"; return 1; }
  node --check "$OUT/game.js" || { echo "game.js tiene errores, no se instala"; return 1; }
  cp "$OUT/game.js" www/game.js && echo "game.js instalado"
}

ultima() { gh run list --commit "$(git rev-parse HEAD)" --limit 1 --json databaseId -q '.[0].databaseId'; }

publicar() {
  node --check www/game.js || return 1
  npx cap sync android || return 1
  git add www j2me-soltia || return 1
  if ! git diff --cached --quiet; then
    git diff --cached --stat
    read -rp "Describe el cambio: " msg
    git commit -m "${msg:-Actualizar juego}" || return 1
  fi
  git push origin main || return 1
  id=""
  for i in $(seq 1 30); do
    id=$(ultima); [ -n "$id" ] && break; sleep 3
  done
  [ -n "$id" ] || { echo "No aparecio la compilacion"; return 1; }
  gh run watch "$id" --exit-status && descargar
}

descargar() {
  id=$(ultima)
  [ -n "$id" ] || { echo "No hay compilacion de este commit"; return 1; }
  tmp=$(mktemp -d)
  gh run download "$id" -n WindOfSoltia-APK -D "$tmp" || return 1
  apk="$OUT/WindOfSoltia-$(date +%m%d-%H%M).apk"
  cp "$tmp/app-debug.apk" "$apk" && echo "LISTO: $apk"
  rm -rf "$tmp"
}

while true; do
  echo
  echo "===== CONSOLA SOLTIA ====="
  echo "1) Estado del proyecto"
  echo "2) Instalar game.js de Descargas"
  echo "3) Publicar y compilar APK"
  echo "4) Descargar ultimo APK"
  echo "5) Ver error de compilacion"
  echo "6) Historial de cambios"
  echo "0) Salir"
  read -rp "Opcion: " op || break
  case "$op" in
    1) git status --short --branch ;;
    2) instalar ;;
    3) publicar ;;
    4) descargar ;;
    5) gh run view "$(ultima)" --log-failed ;;
    6) git --no-pager log --oneline -15 ;;
    0) break ;;
    *) echo "Opcion no valida" ;;
  esac
done
