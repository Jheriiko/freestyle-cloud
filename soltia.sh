set -e
cd ~/wind-of-soltia-apk
OUT=/sdcard/Download
[ -f "$OUT/game.js" ] || { echo "Falta game.js en Descargas"; exit 1; }
cp "$OUT/game.js" www/game.js
npx cap sync android
git add www/game.js
git diff --cached --quiet || git commit -m "Mejora extrema de graficos"
git push origin main

SHA=$(git rev-parse HEAD)
RUN_ID=""
for i in $(seq 1 30); do
  RUN_ID=$(gh run list --commit "$SHA" --limit 1 --json databaseId -q '.[0].databaseId')
  [ -n "$RUN_ID" ] && break
  sleep 3
done
[ -n "$RUN_ID" ] || { echo "No aparecio la compilacion"; exit 1; }
gh run watch "$RUN_ID" --exit-status

rm -rf ~/soltia_artifacts
gh run download "$RUN_ID" -D ~/soltia_artifacts
cp ~/soltia_artifacts/WindOfSoltia-APK/app-debug.apk "$OUT/WindOfSoltia-v1.2.apk"
echo "LISTO: Descargas/WindOfSoltia-v1.2.apk"
