#!/bin/bash
case "$1" in
 start)
  tmux kill-session -t bot 2>/dev/null
  pkill -f "node index.js" 2>/dev/null
  sleep 2
  termux-wake-lock
  tmux new -d -s bot 'while true; do ~/botwa/iniciar.sh >> ~/botwa/bot.log 2>&1; [ $? -eq 100 ] && break; sleep 5; done'
  echo "bot iniciado" ;;
 stop)
  tmux kill-session -t bot 2>/dev/null
  pkill -f "node index.js" 2>/dev/null
  termux-wake-unlock
  echo "bot detenido" ;;
 log)
  tail -n 30 -f ~/botwa/bot.log ;;
 estado)
  pgrep -f "node index.js" >/dev/null && echo "corriendo" || echo "parado"
  tail -n 5 ~/botwa/bot.log ;;
 *)
  echo "uso: ~/bot.sh start | stop | log | estado" ;;
esac
