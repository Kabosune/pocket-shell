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
const state = vm.createContext({
    target: {lastIpcObject: {class: "com.libretro.RetroArch"}},
    Wm: {inShell: false, sendShortcut: (_, key) => events.push(key)},
    homeHold: {...timer}, backStuck: {...timer}, shotKeys: [], directions: [],
    orphanUpAt: 0, held: "", homeDown: false, backUsed: false, backDown: false, menuStickDown: false,
    pressed: key => key === "back" ? state.press() : events.push(key),
    released: key => { if (key !== "back") events.push("up " + key); }
});
state.controller = state.AppBack = state;
const run = code => vm.runInContext(code, state);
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
down(); up(); check();
down(); pad("down l3", "down l3"); up(); pad("up l3"); check("F1");
down(); pad("down l3", "up l3", "down l3", "up l3"); timeout(); up(); check("F1");
down(); timeout(); up(); check();
down(); pad("down r1", "up r1"); up(); check("screenshot");
pad("down home", "up home"); check("home", "up home");
pad("down home", "down l1", "up l1", "up home"); check("screenshot", "up home");
down(); pad("down l3"); state.target = null; state.onTargetChanged();
pad("up l3"); up(); check("F1");
state.target = {wayland: {appId: "com.libretro.RetroArch"}};
down(); pad("down l3", "up l3"); up(); check("F1");
down(); state.target = {lastIpcObject: {class: "other"}}; state.onTargetChanged(); up(); check();
down(); up(); check("Escape");
