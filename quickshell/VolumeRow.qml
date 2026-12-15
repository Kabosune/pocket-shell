import QtQuick
import Quickshell.Services.Pipewire

// Volume row for Quick settings, on PipeWire's default output.
// Tap the speaker (or press A) to mute. The slider runs to Store.maxVolume:
// 100%, or 150% with "Volume: Up to 150%" in the Start menu, where the part
// past 100% is marked and tinted.
SettingRow {
    id: volumeRow

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool ready: sink !== null && sink.audio !== null
    readonly property bool muted: ready && sink.audio.muted
    readonly property real volume: ready ? sink.audio.volume : 0

    function setVolume(v) {
        if (!ready)
            return;
        sink.audio.volume = Math.max(0, Math.min(Store.maxVolume, v));
        if (sink.audio.muted && v > 0)
            sink.audio.muted = false;
    }

    function step(delta) {
        // Snap to whole steps, so 100% is always a stop on the way up
        if (ready)
            setVolume(Math.round((sink.audio.volume + delta) * 100) / 100);
    }

    function toggleMute() {
        if (!ready)
            return;
        sink.audio.muted = !sink.audio.muted;
        Sfx.play(sink.audio.muted ? "toggle-off" : "toggle-on", 2);
    }

    label: "Volume"
    glyph: muted ? Icons.volumeOff : Icons.volume
    value: Math.min(1, volume / Store.maxVolume)
    valueText: `${Math.round(volume * 100)}%`
    note: !ready ? "No audio output" : muted ? "Muted" : ""
    usable: ready
    warnFrom: Store.maxVolume > 1 ? 1 / Store.maxVolume : -1
    warning: volume > 1.005
    // A drag that lands near 100% snaps to it, so it is easy to stop there
    onMoved: v => {
        const target = v * Store.maxVolume;
        volumeRow.setVolume(Store.maxVolume > 1 && Math.abs(target - 1) < 0.03 ? 1 : target);
    }
    onIconTapped: volumeRow.toggleMute()

    PwObjectTracker {
        objects: [volumeRow.sink]
    }
}
