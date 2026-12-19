# RetroArch maintenance

Run `node tools/test-controller.cjs` and `bash tools/test-retroarch.sh`
from the repository root. These use simulated QML events and temporary
config and process fixtures. They do not exercise a compositor or emulator.

Keep the Hyprland rule scoped to the native class. Preserve pause on focus
loss and ANR detection. QuickAccess arrives through F20 IPC and L3 through
SDL. Test both release orders, timeout, focus changes, Home and screenshots.
On [Hyprland 0.57.2](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/bindings/LuaBindingsDispatchers.cpp#L410-L465)
use Lua `hl.dsp.send_key_state` for F1 down and up about 120 ms apart.
Pin both to the original window address and release early on focus loss.
Legacy configs retain a targeted shortcut. Allow SDL L3 to lead IPC by
100 ms only while still held. On authorized disposable content try quick
and deliberate chords, hold through timeout, switch focus mid-pulse and
check for exactly one toggle per chord, no stuck keys or stray F1, and
unchanged solo L3 gameplay, Home and shoulder screenshots.

For native RetroArch menus keep `menu_swap_ok_cancel_buttons` false.
[RetroArch 1.22.2](https://github.com/libretro/RetroArch/blob/v1.22.2/menu/menu_driver.c#L4954-L4957)
then confirms with RetroPad A (udev button 1, east) and cancels with B
(button 0, south) on the virtual Xbox 360 pad. Never remap gameplay for
menu navigation. Run menu setup only after a clean quit. Verify both
directions in the Quick Menu and confirm gameplay A/B still work.

RetroArch 1.22.2 loads overrides before content and SaveRAM initialization
in [runloop.c](https://github.com/libretro/RetroArch/blob/v1.22.2/runloop.c#L4748).
The [autosave handler](https://github.com/libretro/RetroArch/blob/v1.22.2/retroarch.c#L3859)
requires a nonzero interval. Keep setup scoped to mGBA and preserve existing
overrides. Never use live saves or states as test fixtures.

On authorized hardware use disposable content. Check repeated Home and
resume for pause and responsiveness, duplicate launch rejection, changed
SaveRAM on disk after 10 seconds and reload after a clean quit. Verify
Recents close separately. Record process start times alongside save mtimes.
