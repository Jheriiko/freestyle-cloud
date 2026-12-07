#!/data/data/com.termux/files/usr/bin/bash
set -e

echo "[1/3] Buscando instalación global de @anthropic-ai/claude-code en Termux..."
NPM_ROOT=$(npm root -g 2>/dev/null || echo "$PREFIX/lib/node_modules")
INSTALL_SCRIPT="$NPM_ROOT/@anthropic-ai/claude-code/install.cjs"

if [ -f "$INSTALL_SCRIPT" ]; then
  echo "Ejecutando postinstall en: $INSTALL_SCRIPT"
  node "$INSTALL_SCRIPT" || true
else
  echo "Reinstalando @anthropic-ai/claude-code con scripts habilitados..."
  npm install -g @anthropic-ai/claude-code --ignore-scripts=false || true
fi

echo "[2/3] Probando comando claude en Termux nativo..."
if claude --version >/dev/null 2>&1; then
  echo "¡Éxito! Claude Code funcionando en Termux nativo:"
  claude --version
  exit 0
fi

echo "[3/3] Termux nativo no soporta el binario precompilado directamente."
echo "Verificando contenedor proot-distro (Ubuntu) para enlazar ~/.claude/skills..."
if command -v proot-distro >/dev/null 2>&1; then
  DISTRO=$(proot-distro list 2>/dev/null | grep -E "installed|ubuntu|archlinux" | head -n 1 | awk '{print $1}' || true)
  echo "Contenedores detectados:"
  proot-distro list || true
  echo ""
  echo "Si usas Ubuntu en proot-distro, entra con:"
  echo "  proot-distro login ubuntu --shared-tmp"
  echo "y dentro ejecuta:"
  echo "  mkdir -p ~/.claude/skills && cp -r /data/data/com.termux/files/home/replica-skill/* ~/.claude/skills/ && npm install -g @anthropic-ai/claude-code"
fi
