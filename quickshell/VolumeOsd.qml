import QtQuick
import Quickshell.Services.Pipewire

// On-screen volume level. Appears when the volume changes (hardware
// buttons, Quick settings or another app) and fades after a moment.
Item {
    id: osd

    property bool showing: false
    property bool primed: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool ready: sink !== null && sink.audio !== null
    readonly property real volume: ready ? sink.audio.volume : 0
    readonly property bool muted: ready && sink.audio.muted

    function poke() {
        if (!primed || !ready)
            return;
        showing = true;
        hideTimer.restart();
        if (!muted)
            Sfx.play("move", 0);
    }

    onVolumeChanged: poke()
    onMutedChanged: poke()

    PwObjectTracker {
        objects: [osd.sink]
    }

    // Volume over 100% switched off while above it: back down to 100%.
    // Done here because this is always loaded and tracking the output.
    Connections {
        target: Store
        function onVolumeBoostChanged() {
            if (!Store.volumeBoost && osd.ready && osd.sink.audio.volume > 1)
                osd.sink.audio.volume = 1;
        }
    }

    // Don't pop up for the values read at start-up
    Timer {
        interval: 2000
        running: true
        onTriggered: osd.primed = true
    }

    Timer {
        id: hideTimer
        interval: 1400
        onTriggered: osd.showing = false
    }

    Surface {
        anchors.fill: parent
        radius: Theme.rPill > 20 ? height / 2 : Theme.rCard
        color: Theme.surfaceStrong

        Row {
            anchors.centerIn: parent
            spacing: 14

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                glyph: osd.muted ? Icons.volumeOff : Icons.volume
                size: 24
                color: Theme.textStrong
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 160
                height: Theme.bevel ? 12 : 8
                radius: Theme.bevel ? Theme.rKey : height / 2
                color: Theme.chip

                // Full bar: Store.maxVolume (100%, or 150% when allowed)
                readonly property real level: osd.muted ? 0 : Math.max(0, Math.min(1, osd.volume / Store.maxVolume))
                readonly property real hundred: width / Store.maxVolume

                Rectangle {
                    width: parent.width * parent.level
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: 80 } }
                }

                // Past 100%: tinted, square-edged at the 100% line
                Rectangle {
                    x: parent.hundred
                    width: Math.max(0, parent.width * parent.level - parent.hundred)
                    visible: Store.maxVolume > 1 && width > 0
                    height: parent.height
                    radius: parent.radius
                    color: Theme.warn
                    Behavior on width { NumberAnimation { duration: 80 } }

                    // Square left end; the right end follows the track
                    Rectangle {
                        width: Math.min(parent.width, parent.radius)
                        height: parent.height
                        color: Theme.warn
                    }
                }

                // The 100% line, while below it
                Rectangle {
                    visible: Store.maxVolume > 1 && parent.width * parent.level < parent.hundred
                    x: parent.hundred - 1
                    width: 2
                    height: parent.height
                    color: Theme.warn
                    opacity: 0.7
                }
            }

            DisplayText {
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                horizontalAlignment: Text.AlignRight
                text: osd.muted ? "Mute" : `${Math.round(osd.volume * 100)}`
                color: !osd.muted && osd.volume > 1.005 ? Theme.warn : Theme.textStrong
                weight: Font.Bold
                size: 16
            }
        }
    }
}
