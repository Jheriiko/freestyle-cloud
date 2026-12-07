#!/data/data/com.termux/files/usr/bin/bash

API_KEY="ark-ae28f7b9-d026-4bea-b231-b803c0eef6f5-22851"
BASE_URL="https://ark.ap-southeast.bytepluses.com/api/v3/chat/completions"
MODEL="${1:-seed-1-6-flash-250615}"

curl -sS -w "\nHTTP_STATUS:%{http_code}\n" -X POST "$BASE_URL" \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  -d "{
    \"model\": \"$MODEL\",
    \"messages\": [
      {\"role\": \"user\", \"content\": \"Responde en una sola frase corta si ya estás activo en Termux.\"}
    ]
  }"
