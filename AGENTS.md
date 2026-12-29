# RetroArch maintenance

Run `node tools/test-controller.cjs` and `bash tools/test-retroarch.sh`
from the repository root. These use simulated QML events and temporary
config and process fixtures. They do not exercise a compositor or emulator.

Keep the Hyprland rule scoped to the native class. Preserve pause on focus
loss and ANR detection. QuickAccess arrives through F20 IPC.
Only for com.libretro.RetroArch forward its held state with Hyprland Lua
send_key_state to code:193 (KEY_F15 + 8). Pin release to the original
address on Back up, timeout, focus loss, Home or disconnect. RetroArch
1.22.2 maps Linux F15 but lacks F20. Merge hotkey devices so keyboard
Enable Hotkeys gates udev menu button 9 (L3). SDL Back is Select (6).
Never synthesize F1. After clean quit run tools/setup-retroarch-hotkeys.sh.
On authorized disposable content check both release orders, quick and
deliberate chords, timeout, focus loss, Home, solo L3
and Select. Verify one native toggle per chord and no stuck modifier.

Home + either shoulder always screenshots and preserves Steam passthrough.
Start > Back screenshots controls Back + either shoulder (state.json key
backScreenshots, default false). Check both modes including Guide + A
fallback and verify no stray Back or Escape on release.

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

# Shell confirm button and Plasma Settings

Pocket Shell UI defaults to right-button confirm (East / Nintendo A) and
bottom-button cancel (South / Nintendo B) via `Store.rightConfirm` (default
`true` in `state.json`), toggled at runtime from Start > Confirm: Right /
Bottom (`SessionSheet.qml`). `Controller.qml` swaps raw `"a"`/`"b"` after
Home/Back chord detection so unprofiled Guide + A fallback, Steam Guide
chords, screenshots and RetroArch hotkeys stay unchanged; InputPlumber and
gameplay bindings are untouched. `HintBar`, `Library`, and `QuickPanel` read
`Controller.confirmLabel`/`cancelLabel`.

`Apps.qml` and `Wm.qml` expose `org.kde.mobile.plasmasettings` as
"Plasma Settings" in the Apps drawer only (not Start menu) via
`DesktopEntries.byId` when installed, bypassing `pocknix-desktop`'s runtime
`NoDisplay=true` shadow without editing system files.

Live RP5 checks passed: clean Quickshell reload with zero QML errors,
`Store.rightConfirm = true` (`A`/`B` hints), `SessionSheet` card `308x470`
on `960x540` with no clipping, `DesktopEntries.byId` resolving
`org.kde.mobile.plasmasettings` (`["plasma-settings", "-x", "all"]`, icon
`image://icon/org.kde.mobile.plasmasettings`) into `Apps.qml` as
"Plasma Settings", and `plasma-settings -x all` opening natively on its
Hyprland workspace (`class: org.kde.mobile.plasmasettings`, `960x540`) and
closing cleanly back to Home. Awaiting physical gamepad check by the owner:
right/bottom confirm/cancel navigation, Start > Confirm toggle and
persistence across restart, focus reveal, Home/Back chords, and pinning
Plasma Settings from Apps / Recents.
