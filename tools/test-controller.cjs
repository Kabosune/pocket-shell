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
    "\nconst actions = " + read("SessionSheet").split("var actions: ")[1].split("\n")[0] +
    "\n" + method(read("SessionSheet"), "activate"), settings);
load();
assert.equal(settings.backScreenshots, false);
for (const enabled of [true, false]) {
    vm.runInContext('activate(actions.indexOf("shots"))', settings);
    assert.deepEqual(JSON.parse(saved).pinned, ["keep"]);
    settings.backScreenshots = !enabled;
    load();
    assert.equal(settings.backScreenshots, enabled);
}
saved = '{"backScreenshots":"true"}';
load();
assert.equal(settings.backScreenshots, false);
const state = vm.createContext({
    Store: settings, chordWindow: 160, pendingShot: {...timer},
    target: {address: "abc", lastIpcObject: {class: "com.libretro.RetroArch"}},
    Hyprland: {usingLua: true, dispatch: request => events.push(request)},
    modifierAddress: "", padCount: 1,
    Wm: {inShell: false, sendShortcut: (_, key) => events.push(key)},
    homeHold: {...timer}, backStuck: {...timer}, shotKeys: [], directions: [],
    orphanUpAt: 0, held: "", homeDown: false, backUsed: false, backDown: false,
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
run(["handle", "back", "onTargetChanged"].map(n => method(input.replace("function back(): void", "function legacy(): void"), n)).join("\n"));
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
