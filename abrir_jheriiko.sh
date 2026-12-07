#!/data/data/com.termux/files/usr/bin/bash
urls=(
  "https://www.7cups.com/@jheriiko"
  "https://allmylinks.com/jheriiko"
  "https://www.chess.com/member/jheriiko"
  "https://www.dailymotion.com/jheriiko"
  "https://discord.com"
  "https://www.duolingo.com/profile/jheriiko"
  "https://forums.envato.com/u/jheriiko"
  "https://www.github.com/jheriiko"
  "https://www.houzz.com/user/jheriiko"
  "https://huggingface.co/jheriiko"
  "https://imgur.com/user/jheriiko"
  "https://medium.com/@jheriiko"
  "https://www.memrise.com/user/jheriiko/"
  "https://pastebin.com/u/jheriiko"
  "https://www.snapchat.com/add/jheriiko"
  "https://www.tiktok.com/@jheriiko"
  "https://www.wattpad.com/user/jheriiko"
  "https://xboxgamertag.com/search/jheriiko"
  "https://www.hunting.ru/forum/members/?username=jheriiko"
  "http://forum.igromania.ru/member.php?username=jheriiko"
  "https://www.opennet.ru/~jheriiko"
  "https://www.pinterest.com/jheriiko/"
  "https://www.baby.ru/u/jheriiko"
)

inicio=${1:-1}
total=${#urls[@]}
for ((i=inicio-1; i<total; i++)); do
  num=$((i+1))
  url="${urls[$i]}"
  echo "[$num/$total] Abriendo: $url"
  termux-open-url "$url"
  read -p "Presiona Enter para la siguiente (o Ctrl+C para salir)..."
done
