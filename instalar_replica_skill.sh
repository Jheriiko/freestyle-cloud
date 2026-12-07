#!/data/data/com.termux/files/usr/bin/bash
set -e

REPO_URL="https://github.com/Jakeschincariol/replica-skill.git"
SRC_DIR="$HOME/replica-skill"
CLAUDE_SKILLS_DIR="$HOME/.claude/skills"
LOG_OUT="/sdcard/Download/replica_skill_auditoria.txt"

echo "[1/4] Verificando git y python en Termux..."
pkg install -y git python >/dev/null 2>&1 || true

echo "[2/4] Clonando o actualizando Jakeschincariol/replica-skill..."
if [ -d "$SRC_DIR/.git" ]; then
  git -C "$SRC_DIR" pull --ff-only
else
  rm -rf "$SRC_DIR"
  git clone --depth 1 "$REPO_URL" "$SRC_DIR"
fi

echo "[3/4] Instalando skills en $CLAUDE_SKILLS_DIR..."
mkdir -p "$CLAUDE_SKILLS_DIR"
cp -r "$SRC_DIR"/. "$CLAUDE_SKILLS_DIR"/

echo "[4/4] Auditando archivos reales y scripts incluidos..."
{
  echo "=== AUDITORÍA REPLICA-SKILL ($(date)) ==="
  echo "Ruta fuente: $SRC_DIR"
  echo "Ruta Claude Code: $CLAUDE_SKILLS_DIR"
  echo ""
  echo "--- ÁRBOL DE ARCHIVOS ---"
  find "$SRC_DIR" -maxdepth 3 -not -path '*/.*' | sort
  echo ""
  echo "--- ARCHIVOS SKILL.md DETECTADOS ---"
  find "$SRC_DIR" -name "SKILL.md" | sort
  echo ""
  echo "--- SCRIPTS PYTHON DETECTADOS ---"
  find "$SRC_DIR" -name "*.py" | sort
} | tee "$LOG_OUT"

echo ""
echo "Listo. Resumen guardado en: $LOG_OUT"
echo "Para probarlo en Claude Code, entra a una carpeta de proyecto nueva y ejecuta: claude"
