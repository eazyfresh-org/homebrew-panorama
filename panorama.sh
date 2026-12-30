#!/bin/bash
# Copie l'app dans ~/Applications (chemin stable pour l'ouverture au démarrage) et la lance.
set -euo pipefail

case "$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p)" in
  *fr*) say() { echo "$1"; } ;;
  *)    say() { echo "$2"; } ;;
esac

stop_app() {
  pkill -x Panorama || return 0
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x Panorama >/dev/null || return 0
    sleep 0.3
  done
}

SRC="@APP@"
APP="$HOME/Applications/Panorama.app"
BIN="$APP/Contents/MacOS/Panorama"
case "${1:-}" in
  "") stop_app
      mkdir -p "$HOME/Applications"
      rm -rf "$APP"
      cp -R "$SRC" "$APP"
      chmod -R u+w "$APP"
      open "$APP"
      say "Panorama est lancé : regarde la barre des menus." "Panorama is running: look in the menu bar." ;;
  --version) exec "$SRC/Contents/MacOS/Panorama" "$1" ;;
  --uninstall|--desinstaller)
      stop_app
      if [ -x "$BIN" ]; then "$BIN" --unregister || true; fi
      rm -rf "$APP"
      say "App retirée. Termine avec : brew uninstall panorama" "App removed. Finish with: brew uninstall panorama" ;;
  *) echo "Usage: panorama [--version | --uninstall]"; exit 1 ;;
esac
