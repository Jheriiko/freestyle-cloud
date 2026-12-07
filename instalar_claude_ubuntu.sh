#!/data/data/com.termux/files/usr/bin/bash
set -e

echo "[1/4] Instalando proot-distro en Termux..."
pkg update -y >/dev/null 2>&1 || true
pkg install -y proot-distro >/dev/null 2>&1

echo "[2/4] Instalando Ubuntu en proot-distro (si no existe)..."
if ! proot-distro list 2>/dev/null | grep -qE "ubuntu.*installed"; then
  proot-distro install ubuntu
fi

echo "[3/4] Configurando Node.js, Claude Code y replica-skill dentro de Ubuntu..."
proot-distro login ubuntu --shared-tmp -- bash -lc '
  set -e
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y >/dev/null 2>&1
  apt-get install -y curl git python3 ca-certificates >/dev/null 2>&1
  if ! command -v node >/dev/null 2>&1; then
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash - >/dev/null 2>&1
    apt-get install -y nodejs >/dev/null 2>&1
  fi
  mkdir -p ~/.claude/skills ~/prueba_replica
  cp -r /data/data/com.termux/files/home/replica-skill/* ~/.claude/skills/
  npm install -g @anthropic-ai/claude-code
  echo "Claude Code instalado:"
  claude --version
'

echo "[4/4] Entrando a Ubuntu en ~/prueba_replica..."
proot-distro login ubuntu --shared-tmp -- bash -lc 'cd ~/prueba_replica && exec bash'
