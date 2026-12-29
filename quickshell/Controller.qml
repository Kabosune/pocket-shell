pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Gamepad input. Runs the pocket-input helper (input/pocket-input.c) and
// turns its lines into signals. D-pad and stick directions auto-repeat.
// The Home button sends "home" on a tap and "recents" when held.
// Home + R1 or Home + L1 sends "screenshot" (and neither press counts on
// its own). Back + R1/L1 is opt-in through the Start menu.
//
// Back button: handhelds run through InputPlumber with an Xbox 360-style
// pad have no Back button on that pad. While Pocket Shell runs, its
// InputPlumber profile turns the device's Back into F20, which Hyprland
// catches and sends here (backDown/backUp), so apps never
// see it. Without that profile, InputPlumber sends Back as Guide, then A
// 80 ms later; a Home press followed by A within `chordWindow` is still
// read as "back", and neither the Home nor the A goes to the shell.
Singleton {
    id: controller

    // True after controller input, false after a touch. Focus rings only
    // show while this is true, like a console UI.
    property bool active: false
    property int padCount: 0
    property string padName: ""
    readonly property bool connected: padCount > 0
    // Physical RP5 face-button labels (Nintendo layout: right = A, bottom = B).
    readonly property string confirmLabel: Store.rightConfirm ? "A" : "B"
    readonly property string cancelLabel: Store.rightConfirm ? "B" : "A"

    // `repeat` is true for auto-repeated direction presses.
    signal pressed(string button, bool repeat)
    signal released(string button)

    readonly property var directions: ["up", "down", "left", "right"]
    property string held: ""

    readonly property int chordWindow: 160
    property real homeDownAt: 0
    property bool backChord: false
    property bool homeChord: false
    property bool homeDown: false
    // True when bin/pocket-back has loaded the F20 profile, so Back arrives
    // over IPC rather than as a Home + A chord.
    property bool backProfile: false
    // Back key held (Hyprland reports its press and release over IPC), and
    // whether a chord or native modifier consumed it
    property bool backDown: false
    property bool backUsed: false
    property string modifierAddress: ""

    function holdModifier() {
        if (!Hyprland.usingLua || homeDown || !AppBack.target ||
                AppBack.appId() !== "com.libretro.RetroArch")
            return;
        const address = Wm.addressOf(AppBack.target);
        if (!/^0x[0-9a-f]+$/i.test(address))
            return;
        backUsed = true;
        modifierAddress = address;
        Wm.hotkeyModifier(address, "down");
    }

    function releaseModifier() {
        if (modifierAddress) {
            Wm.hotkeyModifier(modifierAddress, "up");
            modifierAddress = "";
        }
    }
    Component.onDestruction: releaseModifier()
    property bool backExpired: false
    Connections {
        target: AppBack
        function onTargetChanged() {
            controller.releaseModifier();
            if (controller.backDown)
                controller.backUsed = true;
        }
    }
    property real orphanUpAt: 0
    // Shoulder button pressed with Home or Back for a screenshot (its release is swallowed)
    property var shotKeys: []
    // Keep face-button down/up pairs balanced if rightConfirm toggles mid-press.
    property var mappedDown: ({})

    // On the virtual Xbox 360 pad, raw "b" is East (right) and raw "a" is
    // South (bottom). When Store.rightConfirm is on, swap them for shell UI.
    function mapFace(button) {
        if (!Store.rightConfirm)
            return button;
        if (button === "a")
            return "b";
        if (button === "b")
            return "a";
        return button;
    }

    // Unprofiled Back starts as Guide, then sends A about 80 ms later.
    Timer {
        id: pendingShot
        onTriggered: controller.pressed("screenshot", false)
    }

    function handle(line) {
        const space = line.indexOf(" ");
        const kind = space < 0 ? line : line.slice(0, space);
        const arg = space < 0 ? "" : line.slice(space + 1);

        if (kind === "down" && arg === "home") {
            controller.releaseModifier();
            // Home is decided on release: a tap is "home", holding is "recents",
            // and pressing any other input while held cancels both so app/Steam
            // Guide chords pass through without leaving the app.
            homeDownAt = Date.now();
            backChord = false;
            homeChord = false;
            homeDown = true;
            homeHold.restart();
            return;
        }
        // Screenshots: Home + R1/L1 or Back + R1/L1, in the shell and over
        // apps. pocket-input never grabs the pad, so the app still gets the
        // same chord (Steam's Guide + R1 in Moonlight still works too).
        if (kind === "down" && (arg === "r1" || arg === "l1") && (backDown || homeDown)) {
            if (backDown)
                backUsed = true;
            if (homeDown)
                homeChord = true;
            // Screenshot. Stopping the hold timer also means releasing Home
            // won't count as a tap.
            shotKeys = shotKeys.concat([arg]);
            homeHold.stop();
            if (!homeDown || backChord) {
                if (Store.backScreenshots)
                    pressed("screenshot", false);
                return;
            }
            const remaining = chordWindow - (Date.now() - homeDownAt);
            if (!backProfile && remaining > 0) {
                pendingShot.interval = remaining;
                pendingShot.restart();
            } else {
                pressed("screenshot", false);
            }
            return;
        }
        if (kind === "up" && shotKeys.indexOf(arg) >= 0) {
            shotKeys = shotKeys.filter(k => k !== arg);
            return;
        }
        if (kind === "down" && arg === "a" && (homeHold.running || pendingShot.running) &&
                (!backProfile || Wm.inShell) && Date.now() - homeDownAt <= chordWindow) {
            if (pendingShot.running) {
                pendingShot.stop();
                if (Store.backScreenshots)
                    pressed("screenshot", false);
            }
            backChord = true;
            homeHold.stop();
            return;
        }
        if (kind === "up" && arg === "a" && backChord)
            return;
        if (kind === "up" && arg === "home") {
            if (pendingShot.running) {
                pendingShot.stop();
                pressed("screenshot", false);
            }
            homeDown = false;
            if (backChord && !homeChord) {
                // Fires on release, like a phone's back button
                backChord = false;
                homeChord = false;
                active = true;
                pressed("back", false);
                released("back");
                return;
            }
            backChord = false;
            if (homeChord) {
                homeChord = false;
                homeHold.stop();
                released(arg);
                return;
            }
            if (homeHold.running) {
                homeHold.stop();
                pressed("home", false);
            }
            released(arg);
            return;
        }

        // Any other button, trigger or stick press while Home is held turns
        // this into a chord and suppresses go-home, double-tap and Recents.
        if (kind === "down" && homeDown) {
            homeChord = true;
            homeHold.stop();
            return;
        }

        // RetroArch polls L3 directly through udev.
        if (arg === "l3" && AppBack.retroArch)
            return;
        // Right stick is only tracked for Home chords (e.g. Steam mouse chord).
        if (arg === "rstick")
            return;

        if (kind === "down") {
            const button = mapFace(arg);
            if (arg === "a" || arg === "b")
                mappedDown[arg] = button;
            const isDirection = directions.indexOf(button) >= 0;
            // The first direction or confirm press after touch only reveals focus
            // (in the shell; in an app every press counts).
            const revealOnly = !active && Wm.inShell && (isDirection || button === "a");
            active = true;
            if (revealOnly)
                return;
            if (isDirection && (Wm.inShell || PocketPlay.inFront)) {
                held = button;
                repeatTimer.interval = 380;
                repeatTimer.restart();
            }
            pressed(button, false);
        } else if (kind === "up") {
            const button = (arg === "a" || arg === "b") && mappedDown[arg] ? mappedDown[arg] : mapFace(arg);
            if (arg === "a" || arg === "b")
                delete mappedDown[arg];
            if (held === button) {
                held = "";
                repeatTimer.stop();
            }
            released(button);
        } else if (kind === "connected") {
            padCount += 1;
            padName = arg;
        } else if (kind === "disconnected") {
            releaseModifier();
            padCount = Math.max(0, padCount - 1);
        }
    }

    Timer {
        id: homeHold
        interval: 450
        onTriggered: controller.pressed("recents", false)
    }

    Timer {
        id: repeatTimer
        repeat: true
        onTriggered: {
            if (!Wm.inShell && !PocketPlay.inFront) {
                controller.held = "";
                stop();
                return;
            }
            interval = 90;
            if (controller.held !== "")
                controller.pressed(controller.held, true);
        }
    }

    // Check whether bin/pocket-back saved a previous profile for this session.
    Process {
        id: backProbe
        running: true
        command: ["sh", "-c", "dir=\"${XDG_RUNTIME_DIR:-/tmp}/pocket-back\"; [ -d \"$dir\" ] && ls -A \"$dir\" | grep -q ."]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0)
                controller.backProfile = true;
        }
    }

    Process {
        id: helper
        command: ["/usr/local/bin/pocket-input"]
        running: true
        stdout: SplitParser {
            onRead: data => controller.handle(data.trim())
        }
        stderr: SplitParser {
            onRead: data => console.warn(`pocket-input: ${data}`)
        }
        onExited: (exitCode, exitStatus) => {
            controller.padCount = 0;
            pendingShot.stop();
            controller.releaseModifier();
            controller.held = "";
            controller.mappedDown = ({});
            controller.homeDown = false;
            controller.homeChord = false;
            controller.backChord = false;
            homeHold.stop();
            repeatTimer.stop();
            restartTimer.start();
        }
    }

    // The Back button as a key, from Hyprland (see the top of this file)
    IpcHandler {
        target: "controller"

        // Only an unused Back press acts on release.
        function backDown(): void {
            controller.backProfile = true;
            // A quick tap's two calls can arrive the wrong way round; a
            // press right after a lone release belongs to that tap.
            if (controller.backDown || Date.now() - controller.orphanUpAt < 400)
                return;
            controller.backExpired = false;
            controller.backDown = true;
            controller.backUsed = false;
            backStuck.restart();
            controller.holdModifier();
        }

        function backUp(): void {
            controller.releaseModifier();
            controller.backProfile = true;
            if (controller.backExpired) {
                controller.backExpired = false;
                return;
            }
            const wasDown = controller.backDown;
            const used = controller.backUsed;
            controller.backDown = false;
            controller.backUsed = false;
            backStuck.stop();
            if (!wasDown)
                controller.orphanUpAt = Date.now();
            if (!used)
                controller.back();
        }

        // Older Hyprland configs call this on press
        function back(): void {
            controller.backProfile = true;
            controller.back();
        }
    }

    function back() {
        active = true;
        pressed("back", false);
        released("back");
    }

    // In case a release never arrives (say the release bind didn't load),
    // don't leave Back "held", and still do the Back
    Timer {
        id: backStuck
        interval: 1500
        onTriggered: {
            controller.releaseModifier();
            const used = controller.backUsed;
            controller.backExpired = true;
            controller.backDown = false;
            controller.backUsed = false;
            if (!used)
                controller.back();
        }
    }

    // If the helper is missing or crashes, try again every few seconds.
    Timer {
        id: restartTimer
        interval: 5000
        onTriggered: helper.running = true
    }
}
