#!/data/data/com.termux/files/usr/bin/bash

API_KEY="sk-ms-qRQTWa7UecSkK313pXPMsSX8xydxXO1iel7TVZJuw1LPvy7qHqrdVDPm"
BASE_URL="https://api.moonshot.ai/v1"
MODEL="${1:-moonshot-v1-8k}"

echo "=== 1. MODELOS DISPONIBLES ==="
curl -sS "$BASE_URL/models" -H "Authorization: Bearer $API_KEY"
echo -e "\n\n=== 2. PRUEBA DE CHAT ($MODEL) ==="
curl -sS -w "\nHTTP_STATUS:%{http_code}\n" -X POST "$BASE_URL/chat/completions" \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  -d "{
    \"model\": \"$MODEL\",
    \"messages\": [
      {\"role\": \"user\", \"content\": \"Responde en una sola frase corta si ya estás activo en Termux.\"}
    ]
  }"
