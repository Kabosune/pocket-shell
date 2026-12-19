pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Gamepad input. Runs the pocket-input helper (input/pocket-input.c) and
// turns its lines into signals. D-pad and stick directions auto-repeat.
// The Home button sends "home" on a tap and "recents" when held.
// Home + R1 or Home + L1 sends "screenshot" (and neither press counts on
// its own). So does Back + R1/L1 with the Back key below.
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
    // whether it was used for a screenshot so its release isn't a Back
    property bool backDown: false
    property bool backUsed: false
    property bool menuStickDown: false
    property string menuAddress: ""

    // SDL can beat the F20 IPC call. Only join a still-held, fresh press.
    Timer {
        id: earlyStick
        interval: 100
    }
    Timer {
        id: menuRelease
        interval: 120
        onTriggered: controller.releaseMenu()
    }

    function pressMenu() {
        earlyStick.stop();
        if (backUsed || !AppBack.retroArch || homeDown)
            return;
        backUsed = true;
        if (menuAddress)
            return;
        const address = Wm.addressOf(AppBack.target);
        if (!/^0x[0-9a-f]+$/i.test(address))
            return;
        menuAddress = address;
        menuRelease.restart();
        Wm.menuKey(address, "down");
    }

    function releaseMenu() {
        earlyStick.stop();
        menuRelease.stop();
        if (menuAddress) {
            Wm.menuKey(menuAddress, "up");
            menuAddress = "";
        }
    }
    Component.onDestruction: releaseMenu()
    property bool backExpired: false
    Connections {
        target: AppBack
        function onTargetChanged() {
            controller.releaseMenu();
            if (controller.backDown)
                controller.backUsed = true;
        }
    }
    property real orphanUpAt: 0
    // Shoulder button pressed with Home or Back for a screenshot (its release is swallowed)
    property var shotKeys: []

    function handle(line) {
        const space = line.indexOf(" ");
        const kind = space < 0 ? line : line.slice(0, space);
        const arg = space < 0 ? "" : line.slice(space + 1);

        if (kind === "down" && arg === "home") {
            earlyStick.stop();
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
            pressed("screenshot", false);
            return;
        }
        if (kind === "up" && shotKeys.indexOf(arg) >= 0) {
            shotKeys = shotKeys.filter(k => k !== arg);
            return;
        }
        if (kind === "down" && arg === "a" && homeHold.running && (!backProfile || Wm.inShell) && Date.now() - homeDownAt <= chordWindow) {
            backChord = true;
            homeHold.stop();
            return;
        }
        if (kind === "up" && arg === "a" && backChord)
            return;
        if (kind === "up" && arg === "home") {
            homeDown = false;
            if (backChord) {
                // Fires on release, like a phone's back button
                backChord = false;
                homeChord = false;
                active = true;
                pressed("back", false);
                released("back");
                return;
            }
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

        // F20 is the modifier. Consume both SDL edges even if Back is
        // released first or focus moves before the stick comes up.
        if (arg === "l3") {
            if (menuStickDown) {
                if (kind === "up") {
                    earlyStick.stop();
                    menuStickDown = false;
                }
                return;
            }
            if (kind === "down" && AppBack.retroArch) {
                menuStickDown = true;
                if (backDown)
                    pressMenu();
                else
                    earlyStick.restart();
                return;
            }
        }
        // Right stick is only tracked for Home chords (e.g. Steam mouse chord).
        if (arg === "rstick")
            return;

        if (kind === "down") {
            const isDirection = directions.indexOf(arg) >= 0;
            // The first direction or A press after touch only reveals focus
            // (in the shell; in an app every press counts).
            const revealOnly = !active && Wm.inShell && (isDirection || arg === "a");
            active = true;
            if (revealOnly)
                return;
            if (isDirection && (Wm.inShell || PocketPlay.inFront)) {
                held = arg;
                repeatTimer.interval = 380;
                repeatTimer.restart();
            }
            pressed(arg, false);
        } else if (kind === "up") {
            if (held === arg) {
                held = "";
                repeatTimer.stop();
            }
            released(arg);
        } else if (kind === "connected") {
            padCount += 1;
            padName = arg;
        } else if (kind === "disconnected") {
            releaseMenu();
            menuStickDown = false;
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
            controller.releaseMenu();
            controller.held = "";
            controller.homeDown = false;
            controller.menuStickDown = false;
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

        // Back acts on release, so Back + R1/L1 can be a screenshot instead.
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
            if (earlyStick.running && controller.menuStickDown)
                controller.pressMenu();
        }

        function backUp(): void {
            earlyStick.stop();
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
