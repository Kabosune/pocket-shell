#!/bin/bash
# Only opt the native mGBA core into periodic SaveRAM writes. Never edit
# the main configuration, an existing override, or any game data.
set -eu
root="${XDG_CONFIG_HOME:-$HOME/.config}/retroarch"
cfg="$root/retroarch.cfg"
override="$root/config/mGBA/mGBA.cfg"
[[ -f "$cfg" && ! -e "$override" && ! -L "$override" ]] || exit 0
if pgrep -u "$UID" -x retroarch >/dev/null; then
  echo "Skipping mGBA setup while RetroArch is running."
  exit 0
fi
# Only the stock zero setting. Leave includes and ambiguous configs alone.
if [[ "$(grep -E '^[[:space:]]*(autosave_interval[[:space:]]*=|#include)' "$cfg")" == 'autosave_interval = "0"' ]]; then
  mkdir -p "$(dirname "$override")"
  (set -C; printf '%s\n' 'autosave_interval = "10"' > "$override")
  echo "RetroArch: enabled mGBA SaveRAM writes every 10 seconds."
fi
