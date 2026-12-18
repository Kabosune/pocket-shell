pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// What the Back button does inside an app. The app in front is matched by
// its app id (Wayland) / window class (X11), and gets the key or shortcut
// listed for it; anything not listed gets Escape.
//
// Each rule: { match: /regexp on the app id/, mods: "", key: "F1" }.
// Key names are Hyprland's (xkb names: F1, Escape, Left...).
Singleton {
    id: back

    readonly property var rules: [
        // Web browsers, and KDE apps such as PlasmaTube: previous page
        { match: /angelfish|firefox|chromium|falkon|plasmatube/i, mods: "ALT", key: "Left" },
        // Moonlight: Escape goes back in its menus; while streaming it
        // reaches the PC as Escape, the usual "back" in PC games
        { match: /moonlight/i, mods: "", key: "Escape" }
    ]
    readonly property var fallback: ({ mods: "", key: "Escape" })

    readonly property var target: Wm.inShell ? null : Hyprland.activeToplevel
    readonly property bool retroArch: target !== null &&
        (/^(com\.libretro\.|org\.libretro\.)?retroarch$/i.test(appId()) ||
         /^(com\.libretro\.|org\.libretro\.)?retroarch$/i.test((target.lastIpcObject || {})["class"] || ""))

    function appId() {
        const t = target;
        if (!t)
            return "";
        if (t.wayland && t.wayland.appId)
            return t.wayland.appId;
        const ipc = t.lastIpcObject;
        return ipc && ipc["class"] ? ipc["class"] : "";
    }

    function ruleFor(id) {
        for (let i = 0; i < rules.length; i++) {
            if (rules[i].match.test(id))
                return rules[i];
        }
        return fallback;
    }

    function press() {
        // Escape can quit RetroArch. Only Back + L3 sends its menu key.
        if (!target || retroArch || !appId())
            return;
        const rule = ruleFor(appId());
        Wm.sendShortcut(rule.mods, rule.key);
    }
}
