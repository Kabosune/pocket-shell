#!/bin/bash
# Native RetroArch only. The Xbox 360 udev profile already maps RetroPad
# A to east and B to south. Leave the gameplay bindings alone.
set -eu
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/retroarch/retroarch.cfg"
[[ -f "$cfg" && ! -L "$cfg" ]] || exit 0
key=menu_swap_ok_cancel_buttons
# Only change one unambiguous, stock-format assignment.
[[ "$(grep -E "^[[:space:]]*($key[[:space:]]*=|#include)" "$cfg")" == "$key = \"true\"" ]] || exit 0
if pgrep -u "$UID" -x retroarch >/dev/null || [[ $? != 1 ]]; then
  echo "Cannot confirm RetroArch is closed. Run bash tools/setup-retroarch-menu.sh after quitting."
  exit 0
fi
sed -i "s/^$key = \"true\"$/$key = \"false\"/" "$cfg"
echo "RetroArch menus: right confirms, bottom cancels."
