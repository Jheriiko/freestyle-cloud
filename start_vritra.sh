#!/bin/bash

API_KEY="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"
MODELO="cognitivecomputations/dolphin-mistral-24b-venice-edition"

echo "⚙️ Configurando VritraAI..."

python3 -c "
import json
import os

rutas = [
    os.path.expanduser('~/.config/vritraai/config.json'),
    os.path.expanduser('~/.vritraai/config.json'),
    os.path.expanduser('~/.vritraai.json')
]

for ruta in rutas:
    directorio = os.path.dirname(ruta)
    if directorio and not os.path.exists(directorio):
        os.makedirs(directorio, exist_ok=True)
        
    config = {}
    if os.path.exists(ruta):
        try:
            with open(ruta, 'r') as f:
                config = json.load(f)
        except Exception:
            pass
            
    if 'api_keys' not in config:
        config['api_keys'] = {}
    config['api_keys']['openrouter'] = '$API_KEY'
    config['provider'] = 'openrouter'
    config['model'] = '$MODELO'
    
    with open(ruta, 'w') as f:
        json.dump(config, f, indent=2)

print('✅ Configuración inyectada correctamente.')
"

echo "🚀 Iniciando VritraAI..."
sleep 1
vritraai
