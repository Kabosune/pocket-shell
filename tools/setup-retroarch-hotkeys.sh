#!/bin/bash
# Native Wayland RetroArch, RP5 InputPlumber Xbox 360 target.
set -eu
dir="${XDG_CONFIG_HOME:-$HOME/.config}/retroarch"
cfg="$dir/retroarch.cfg"
pad="$dir/autoconfig/udev/Microsoft X-Box 360 pad.cfg"
[[ -f "$cfg" && ! -L "$cfg" && -f "$pad" ]] || exit 0
grep -Fxq 'input_l3_btn = "9"' "$pad" || exit 0
exact() {
  [[ "$(grep -E "^[[:space:]]*$1[[:space:]]*=" "$cfg")" == "$1 = \"$2\"" ]]
}
# Skip ambiguous configs and existing custom assignments.
if grep -Eq '^[[:space:]]*#include|=[[:space:]]*"f15"|_btn[[:space:]]*=[[:space:]]*"9"' "$cfg" ||
   ! exact input_joypad_driver udev ||
   ! exact input_enable_hotkey nul ||
   ! exact input_enable_hotkey_btn nul ||
   ! exact input_enable_hotkey_axis nul ||
   ! exact input_enable_hotkey_mbtn nul ||
   ! exact input_menu_toggle_btn nul ||
   ! exact input_hotkey_device_merge false; then
  exit 0
fi
if pgrep -u "$UID" -x retroarch >/dev/null || [[ $? != 1 ]]; then
  echo "Cannot confirm RetroArch is closed. Retry hotkey setup after quitting."
  exit 0
fi
backup=$(mktemp "$cfg.before-hotkeys.XXXXXX")
cp -p "$cfg" "$backup"
sed -i -e 's/^input_enable_hotkey = "nul"$/input_enable_hotkey = "f15"/' \
       -e 's/^input_hotkey_device_merge = "false"$/input_hotkey_device_merge = "true"/' \
       -e 's/^input_menu_toggle_btn = "nul"$/input_menu_toggle_btn = "9"/' "$cfg"
echo "Enabled native Back hotkeys and Back + L3. Backup $backup"
