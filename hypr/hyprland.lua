hl.monitor({ output = "DSI-1", mode = "1080x1920@60", position = "auto", scale = 2, transform = 1 })

hl.on("hyprland.start", function()
    hl.exec_cmd("quickshell")
    -- A monitor on the USB-C port mirrors this screen and takes the sound
    -- (bin/pocket-dock). Checked by name so a missing helper is harmless.
    hl.exec_cmd("command -v pocket-dock >/dev/null && exec pocket-dock watch")
end)

hl.config({
    general    = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = { rounding = 0, blur = { enabled = false }, shadow = { enabled = false } },
    animations = { enabled = true },
    misc       = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0 },
    -- Keep frame pacing steady for streaming and games: skip FP16 color
    -- management overhead on the SDR panel, avoid strict commit-timing
    -- stalls, and allow direct scanout when an output supports it.
    render     = { cm_enabled = false, commit_timing_enabled = false, direct_scanout = 1 },
    ecosystem  = { no_update_news = true, no_donation_nag = true },
    input      = { kb_layout = "us", touchdevice = { output = "DSI-1", transform = 1 } },
    -- vfr = false keeps compositor cadence locked to the display refresh;
    -- disable_logs = false keeps file logs available for troubleshooting.
    debug      = { vfr = false, disable_logs = false },
})

-- Open Moonlight's SDL streaming window ("<Host> - Moonlight") in true
-- fullscreen (solitary) for clean frame pacing while keeping the Qt
-- launcher UI and dialogs tiled.
hl.window_rule({
    name = "moonlight-stream-fullscreen",
    match = {
        class = "^com\\.moonlight_stream\\.Moonlight$",
        title = "^.* - Moonlight$",
    },
    fullscreen = true,
})

-- Keep frame callbacks flowing behind Home. RetroArch still handles pause
-- on loss of focus and Hyprland still checks for unresponsive clients.
hl.window_rule({
    name = "retroarch-background-frames",
    match = { class = "^com\\.libretro\\.RetroArch$" },
    render_unfocused = true,
})

-- Hardware volume buttons: work everywhere, in games too ("locked" also
-- covers a locked screen; "dont_inhibit" bypasses fullscreen apps such as
-- Moonlight that request Wayland keyboard shortcut inhibition). Pocket Shell
-- shows the level on screen. Up stops at 100%, or at 150% when the Start
-- menu's "Max volume: 150%" is on: the shell keeps that in
-- ~/.local/state/pocket-shell/volume-limit.
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd([[l=1; [ "$(cat "${XDG_STATE_HOME:-$HOME/.local/state}/pocket-shell/volume-limit" 2>/dev/null)" = 1.5 ] && l=1.5; exec wpctl set-volume -l "$l" @DEFAULT_AUDIO_SINK@ 5%+]]), { locked = true, repeating = true, dont_inhibit = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true, dont_inhibit = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true, dont_inhibit = true })

-- The device's Back button, which bin/pocket-back turns into F20. Caught
-- here so no app or streamed game ever sees it; the shell decides what Back
-- does. Bound by keycode (evdev KEY_F20 = 190, + 8) because xkb gives F20
-- other names on some layouts.
-- Press and release both go to the shell, which acts on release so that
-- Back + R1/L1 can take a screenshot instead. "dont_inhibit" keeps Back
-- working when a fullscreen app inhibits compositor shortcuts.
hl.bind("code:198", hl.dsp.exec_cmd("qs ipc call controller backDown"), { dont_inhibit = true })
hl.bind("code:198", hl.dsp.exec_cmd("qs ipc call controller backUp"), { release = true, dont_inhibit = true })
