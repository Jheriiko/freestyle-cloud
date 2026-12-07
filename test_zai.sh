#!/data/data/com.termux/files/usr/bin/bash

API_KEY="0f01922c43b64e019db9a40483005453.fOWmX00xut5MiNdu"
BASE_URL="https://api.z.ai/api/paas/v4"
MODEL="${1:-glm-4.5-flash}"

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
