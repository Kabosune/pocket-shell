#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/.config"
root="$XDG_CONFIG_HOME/retroarch"
mkdir -p "$root/cores"
touch "$root/cores/mgba_libretro.so" "$tmp/Game Name.gba"
override="$root/config/mGBA/mGBA.cfg"
printf 'autosave_interval = "60"\n' > "$root/retroarch.cfg"
pgrep() { return 1; }
retroarch() { exit 99; }
export -f pgrep retroarch
bash tools/setup-mgba.sh
test ! -e "$override"
printf 'autosave_interval = "0"\n' > "$root/retroarch.cfg"
pgrep() { echo 123; }
export -f pgrep
bash tools/setup-mgba.sh
test ! -e "$override"
pgrep() { return 1; }
export -f pgrep
bash tools/setup-mgba.sh
grep -Fx 'autosave_interval = "10"' "$override"
echo custom > "$override"
bash tools/setup-mgba.sh
grep -Fx custom "$override"
grep -Fx 'autosave_interval = "0"' "$root/retroarch.cfg"

cfg="$root/retroarch.cfg"
echo 'input_player1_a_btn = "1"' >> "$cfg"
echo 'menu_swap_scroll_buttons = "true"' >> "$cfg"
echo 'menu_swap_ok_cancel_buttons = "true"' >> "$cfg"
cp "$cfg" "$tmp/original"
for status in 0 2; do
  pgrep() { return "$status"; }
  export -f pgrep
  export status
  bash tools/setup-retroarch-menu.sh
  cmp "$cfg" "$tmp/original"
done
pgrep() { return 1; }
export -f pgrep
for extra in '#include "custom.cfg"' 'menu_swap_ok_cancel_buttons = "false"'; do
  echo "$extra" >> "$cfg"
  cp "$cfg" "$tmp/ambiguous"
  bash tools/setup-retroarch-menu.sh
  cmp "$cfg" "$tmp/ambiguous"
  cp "$tmp/original" "$cfg"
done
sed '$s/"true"/"false"/' "$tmp/original" > "$tmp/expected"
bash tools/setup-retroarch-menu.sh
bash tools/setup-retroarch-menu.sh
cmp "$cfg" "$tmp/expected"
grep -Fx custom "$override"

mkdir -p "$root/autoconfig/udev"
echo 'input_l3_btn = "9"' > "$root/autoconfig/udev/Microsoft X-Box 360 pad.cfg"
cat > "$cfg" <<'EOF'
input_joypad_driver = "udev"
input_enable_hotkey = "nul"
input_enable_hotkey_btn = "nul"
input_enable_hotkey_axis = "nul"
input_enable_hotkey_mbtn = "nul"
input_hotkey_device_merge = "false"
input_menu_toggle_btn = "nul"
input_menu_toggle = "f1"
input_save_state = "k"
EOF
cp "$cfg" "$tmp/stock"
for status in 0 2; do
  pgrep() { return "$status"; }
  export -f pgrep
  bash tools/setup-retroarch-hotkeys.sh
  cmp "$cfg" "$tmp/stock"
done
pgrep() { return 1; }
export -f pgrep
for extra in 'input_menu_toggle_btn = "4"' 'input_pause_toggle = "f15"' 'input_save_state_btn = "9"' '#include "extra.cfg"'; do
  echo "$extra" >> "$cfg"
  cp "$cfg" "$tmp/custom"
  bash tools/setup-retroarch-hotkeys.sh
  cmp "$cfg" "$tmp/custom"
  cp "$tmp/stock" "$cfg"
done
bash tools/setup-retroarch-hotkeys.sh
bash tools/setup-retroarch-hotkeys.sh
cmp "$tmp/stock" "$cfg".before-hotkeys.*
grep -Fx 'input_enable_hotkey = "f15"' "$cfg"
grep -Fx 'input_hotkey_device_merge = "true"' "$cfg"
grep -Fx 'input_menu_toggle_btn = "9"' "$cfg"
grep -Fx 'input_save_state = "k"' "$cfg"

# Substitute a procfs fixture for Linux and Git Bash alike.
mkdir -p "$tmp/proc/123"
sed 's|/proc/|$HOME/proc/|g' bin/pocket-games > "$tmp/games"
pgrep() { echo 123; }
export -f pgrep
printf '%s\0' retroarch -L core "$tmp/Game Name.gba" > "$tmp/proc/123/cmdline"
if bash "$tmp/games" command gba "$tmp/Game Name.gba" 2>"$tmp/error"; then
  exit 1
fi
grep -F 'Already open' "$tmp/error"
bash "$tmp/games" command gba "$tmp/Other.gba" | grep -Fx "$tmp/Other.gba"
