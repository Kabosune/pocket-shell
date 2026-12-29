// Run the actual QML handler bodies with stand-ins for IPC, timers and focus.
const fs = require("node:fs");
const vm = require("node:vm");
const assert = require("node:assert/strict");
const read = name => fs.readFileSync(__dirname + "/../quickshell/" + name + ".qml", "utf8").replace(/\r/g, "");
const input = read("Controller");
const app = read("AppBack");
function method(source, name) {
    const start = source.indexOf("function " + name + "(");
    assert.ok(start >= 0);
    const indent = start - source.lastIndexOf("\n", start) - 1;
    return source.slice(start, source.indexOf("\n" + " ".repeat(indent) + "}", start) + indent + 2)
        .replace(": void", "");
}
const events = [];
const timer = {restart() { this.running = true; }, stop() { this.running = false; }};
const store = read("Store");
let saved = '{"pinned":["keep"]}';
const settings = vm.createContext({
    file: {text: () => saved, setText: text => saved = text},
    Quickshell: {execDetached() {}}, writeVolumeLimit() {}, defaultPins: () => [],
    Sfx: {play() {}}
});
settings.Store = settings;
const load = () => vm.runInContext(store.split("Component.onCompleted: ")[1].split("\n    }\n}")[0] + "\n}", settings);
vm.runInContext(method(store, "save") + "\n" + method(store, "setBackScreenshots") +
    "\n" + method(store, "setRightConfirm") +
    "\nconst actions = " + read("SessionSheet").split("var actions: ")[1].split("\n")[0] +
    "\n" + method(read("SessionSheet"), "activate"), settings);
load();
assert.equal(settings.backScreenshots, false);
assert.equal(settings.rightConfirm, true);
for (const enabled of [true, false]) {
    vm.runInContext('activate(actions.indexOf("shots"))', settings);
    assert.deepEqual(JSON.parse(saved).pinned, ["keep"]);
    settings.backScreenshots = !enabled;
    load();
    assert.equal(settings.backScreenshots, enabled);
}
saved = '{"backScreenshots":"true","rightConfirm":"false"}';
load();
assert.equal(settings.backScreenshots, false);
assert.equal(settings.rightConfirm, true);
saved = '{"pinned":["keep"]}';
load();
assert.equal(settings.rightConfirm, true);
for (const enabled of [false, true]) {
    vm.runInContext('activate(actions.indexOf("confirm"))', settings);
    assert.deepEqual(JSON.parse(saved).pinned, ["keep"]);
    assert.equal(JSON.parse(saved).rightConfirm, enabled);
    settings.rightConfirm = !enabled;
    load();
    assert.equal(settings.rightConfirm, enabled);
}
const state = vm.createContext({
    Store: settings, chordWindow: 160, pendingShot: {...timer},
    target: {address: "abc", lastIpcObject: {class: "com.libretro.RetroArch"}},
    Hyprland: {usingLua: true, dispatch: request => events.push(request)},
    modifierAddress: "", padCount: 1,
    Wm: {inShell: false, sendShortcut: (_, key) => events.push(key)},
    homeHold: {...timer}, backStuck: {...timer}, shotKeys: [], directions: ["up", "down", "left", "right"],
    orphanUpAt: 0, held: "", active: true, mappedDown: {}, homeDown: false, backUsed: false, backDown: false,
    PocketPlay: {inFront: false}, repeatTimer: {...timer},
    pressed: key => key === "back" ? state.press() : events.push(key),
    released: key => { if (key !== "back") events.push("up " + key); }
});
state.controller = state.AppBack = state;
const run = code => vm.runInContext(code, state);
for (const name of ["hotkeyModifier", "addressOf"])
    state.Wm[name] = run("(" + method(read("Wm"), name) + ")");
run(["holdModifier", "releaseModifier"].map(n => method(input, n)).join("\n"));
run(["appId", "press", "ruleFor"].map(n => method(app, n)).join("\n"));
run("const rules = " + app.split("var rules: ")[1].split("\n    readonly")[0] +
    '\nconst fallback = {mods:"",key:"Escape"}');
Object.defineProperty(state, "retroArch", {get: () => run(app.split("bool retroArch: ")[1].split("\n\n")[0])});
run(["mapFace", "handle", "back", "onTargetChanged"].map(n => method(input.replace("function back(): void", "function legacy(): void"), n)).join("\n"));
const down = run("(" + method(input, "backDown") + ")");
const up = run("(" + method(input, "backUp") + ")");
const timeout = () => run("{" + input.split("id: backStuck")[1].split("onTriggered: {")[1].split("\n        }")[0] + "}");
const pad = (...lines) => lines.forEach(line => state.handle(line));
const check = (...expected) => assert.deepEqual(events.splice(0), expected);
const key = edge => `hl.dsp.send_key_state({ mods = "", key = "code:193", state = "${edge}", window = "address:0xabc" })`;

const held = key("down"), released = key("up");
down(); down(); check(held); pad("down l3"); up(); check(released); pad("up l3"); check();
down(); pad("down l3", "up l3"); check(held); up(); check(released);
pad("down l3", "up l3"); check();
down(); timeout(); up(); check(held, released);
for (const enabled of [false, true]) {
    settings.backScreenshots = enabled;
    for (const shoulder of ["l1", "r1"]) {
        down(); pad("down " + shoulder); up(); pad("up " + shoulder);
        check(held, ...(enabled ? ["screenshot"] : []), released);
        pad("down home", "down " + shoulder, "up home", "up " + shoulder);
        check("screenshot", "up home");
    }
}
pad("down home", "up home"); check("home", "up home");
pad("down home", "down l1", "up l1", "up home"); check("screenshot", "up home");
down(); pad("down home"); check(held, released); up(); pad("up home"); check("home", "up home");
down(); pad("disconnected"); up(); check(held, released);
down(); state.target = {address:"def", lastIpcObject:{class:"other"}}; state.onTargetChanged();
check(held, released); up(); check();
down(); up(); check("Escape");
for (const enabled of [false, true]) {
    settings.backScreenshots = enabled;
    down(); pad("down r1", "up r1"); up(); check(...(enabled ? ["screenshot"] : []));
    state.backProfile = false;
    for (const sequence of [["down a", "down l1"], ["down l1", "down a"]]) {
        pad("down home", ...sequence, "up a", "up l1", "up home");
        check(...(enabled ? ["screenshot"] : []), "up home");
    }
    pad("down home", "down r1", "up r1", "up home"); check("screenshot", "up home");
    pad("down home", "down a", "up a", "up home"); check("Escape");
}
state.target.lastIpcObject.class = "org.libretro.RetroArch";
down(); up(); check();
state.target.lastIpcObject.class = "com.libretro.RetroArch";
state.Hyprland.usingLua = false;
down(); up(); check();

// Right-button confirm default (rightConfirm = true) vs bottom-button confirm (false)
const confirmLabel = () => run(input.split("string confirmLabel: ")[1].split("\n")[0]);
const cancelLabel = () => run(input.split("string cancelLabel: ")[1].split("\n")[0]);
settings.rightConfirm = true;
state.Wm.inShell = true;
state.active = true;
assert.equal(confirmLabel(), "A");
assert.equal(cancelLabel(), "B");
pad("down b", "up b"); check("a", "up a");
pad("down a", "up a"); check("b", "up b");
pad("down x", "up x", "down y", "up y"); check("x", "up x", "y", "up y");

// Focus reveal follows the active confirm button
state.active = false;
pad("down b", "up b"); check("up a");
assert.equal(state.active, true);
state.active = false;
pad("down a", "up a"); check("b", "up b");
assert.equal(state.active, true);

// Toggling rightConfirm mid-press keeps down/up balanced
pad("down b"); check("a");
settings.rightConfirm = false;
assert.equal(confirmLabel(), "B");
assert.equal(cancelLabel(), "A");
pad("up b"); check("up a");
pad("down a", "up a"); check("a", "up a");
pad("down b", "up b"); check("b", "up b");
state.active = false;
pad("down a", "up a"); check("up a");
assert.equal(state.active, true);
state.active = false;
pad("down b", "up b"); check("b", "up b");
assert.equal(state.active, true);

// Home chords and unprofiled Home + raw A Back fallback stay intact in both modes
state.Wm.inShell = false;
state.target = {address: "def", lastIpcObject: {class: "other"}};
for (const rightConfirm of [true, false]) {
    settings.rightConfirm = rightConfirm;
    state.backProfile = false;
    pad("down home", "down a", "up a", "up home"); check("Escape");
    state.backProfile = true;
    pad("down home", "down a", "up a", "up home"); check("up " + (rightConfirm ? "b" : "a"), "up home");
    pad("down home", "down b", "up b", "up home"); check("up " + (rightConfirm ? "a" : "b"), "up home");
}

// Apps drawer Plasma Settings exposure and Wm matching/naming
const wmSrc = read("Wm");
const appsSrc = read("Apps");
const plasmaEntry = {
    id: "org.kde.mobile.plasmasettings",
    name: "Settings",
    icon: "org.kde.mobile.plasmasettings",
    command: ["plasma-settings", "-x", "all"],
    startupClass: ""
};
const okularEntry = {id: "org.kde.okular", name: "Okular", icon: "okular", command: ["okular"], startupClass: ""};
const selfEntry = {id: "pocket-shell", name: "Pocket Shell", icon: "pocket-shell", command: ["pocket-shell"], startupClass: ""};
const wmCtx = vm.createContext({
    DesktopEntries: {
        byId: id => id === plasmaEntry.id ? plasmaEntry : id === okularEntry.id ? okularEntry : null,
        heuristicLookup: () => null
    }
});
vm.runInContext(
    "var extraAppIds = " + wmSrc.split("var extraAppIds: ")[1].split("\n")[0] + "\n" +
    "var appNameOverrides = " + wmSrc.split("var appNameOverrides: ")[1].split("\n    function")[0] + "\n" +
    ["entryName", "classMatches", "entryFor", "appName"].map(n => method(wmSrc, n)).join("\n"),
    wmCtx
);
assert.equal(wmCtx.entryName(plasmaEntry), "Plasma Settings");
assert.equal(wmCtx.entryName(okularEntry), "Okular");
assert.equal(wmCtx.classMatches(plasmaEntry, "org.kde.mobile.plasmasettings"), true);
assert.equal(wmCtx.classMatches(plasmaEntry, "plasma-settings"), true);
assert.equal(wmCtx.classMatches(plasmaEntry, "plasmasettings"), true);
assert.equal(wmCtx.entryFor({lastIpcObject: {class: "org.kde.mobile.plasmasettings"}}), plasmaEntry);
assert.equal(wmCtx.entryFor({lastIpcObject: {class: "plasma-settings"}}), plasmaEntry);
assert.equal(wmCtx.appName({lastIpcObject: {class: "plasma-settings"}, title: "Settings"}), "Plasma Settings");

const appsBody = appsSrc.split("readonly property var apps: {")[1].split("\n    }\n")[0];
const evalApps = (visible, byIdMap) => vm.runInContext("(function() {\n" + appsBody + "\n})()", vm.createContext({
    hiddenIds: ["pocket-shell"],
    Wm: {extraAppIds: wmCtx.extraAppIds, entryName: wmCtx.entryName},
    DesktopEntries: {
        applications: {values: visible},
        byId: id => byIdMap[id] || null
    }
}));
// Hidden via NoDisplay shadow: surfaced via byId and sorted under P
assert.deepEqual(
    evalApps([selfEntry, okularEntry], {[plasmaEntry.id]: plasmaEntry}).map(e => wmCtx.entryName(e)),
    ["Okular", "Plasma Settings"]
);
// Already visible in applications: no duplicate
assert.deepEqual(
    evalApps([plasmaEntry, okularEntry], {[plasmaEntry.id]: plasmaEntry}).map(e => e.id),
    [okularEntry.id, plasmaEntry.id]
);
// Not installed on device: omitted
assert.deepEqual(
    evalApps([okularEntry], {}).map(e => e.id),
    [okularEntry.id]
);
