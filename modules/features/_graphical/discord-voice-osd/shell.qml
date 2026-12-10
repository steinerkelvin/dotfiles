// Discord mute/deafen tag, drawn on the overlay layer so it shows above
// fullscreen windows (games). Click-through. Shown only while muted or
// deafened AND a game listed in `apps` has focus, on that game's output.
// Voice state comes from discord-voice-state (Equibop's tray icon), focus
// from niri-focus (niri's event stream); see those scripts.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // niri app_ids the tag shows over.
    readonly property var apps: ["cs2"]

    property string voiceState: "none"
    property string focusedApp: "-"
    property string focusedOutput: "-"
    readonly property bool shown: (voiceState === "muted" || voiceState === "deafened")
        && apps.indexOf(focusedApp) !== -1

    Process {
        id: voiceWatcher
        command: ["@voiceState@"]
        running: true
        stdout: SplitParser {
            onRead: data => root.voiceState = data.trim()
        }
        onRunningChanged: if (!running) {
            root.voiceState = "none";
            voiceRestart.start();
        }
    }

    Timer {
        id: voiceRestart
        interval: 3000
        onTriggered: voiceWatcher.running = true
    }

    Process {
        id: focusWatcher
        command: ["@niriFocus@"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                const parts = data.trim().split(" ");
                root.focusedApp = parts[0] || "-";
                root.focusedOutput = parts[1] || "-";
            }
        }
        onRunningChanged: if (!running) {
            root.focusedApp = "-";
            focusRestart.start();
        }
    }

    Timer {
        id: focusRestart
        interval: 3000
        onTriggered: focusWatcher.running = true
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            visible: root.shown && modelData.name === root.focusedOutput
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "discord-voice-osd"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}

            // Corner: top-right, clear of the game's own HUD edge.
            anchors.top: true
            anchors.right: true
            margins.top: 6
            margins.right: 6
            implicitWidth: tag.width
            implicitHeight: tag.height

            Rectangle {
                id: tag
                width: label.implicitWidth + 12
                height: label.implicitHeight + 4
                radius: 4
                color: root.voiceState === "deafened" ? "#b38b0000" : "#b3b22222"

                Text {
                    id: label
                    anchors.centerIn: parent
                    text: root.voiceState === "deafened" ? "DEAF" : "MUTED"
                    color: "white"
                    font.pixelSize: 11
                    font.bold: true
                }
            }
        }
    }
}
