#!/bin/bash
read -p "Numero (ej. 573001234567): " N
read -s -p "API key (no se ve): " K; echo
printf 'export PROVEEDOR="gemini"\nexport API_KEY="%s"\nexport NUMERO="%s"\n' "$K" "$N" > ~/botwa/.env
chmod 600 ~/botwa/.env
echo "guardado"
