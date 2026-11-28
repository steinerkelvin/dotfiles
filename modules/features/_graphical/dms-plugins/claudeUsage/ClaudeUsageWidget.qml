import QtQuick
import Quickshell.Io
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

// Polls `k-ai-auth claude usage --json` and shows the live account's
// 5-hour and weekly limits. Left click: details popout. Right click: refresh.
PluginComponent {
    id: root

    layerNamespacePlugin: "claude-usage"

    property int pollMs: 5 * 60 * 1000
    // [{ name, active, error, windows: [{ label, percent, resetsAt }] }]
    property var accounts: []
    property string lastError: ""
    property date lastUpdate: new Date(0)

    readonly property var current: accounts.find(a => a.active) || accounts[0] || null
    readonly property var session: current ? current.windows.find(w => w.kind === "session") || null : null
    readonly property var weekly: {
        if (!current)
            return null;
        const weeks = current.windows.filter(w => w.kind !== "session");
        return weeks.length ? weeks.reduce((a, b) => b.percent > a.percent ? b : a) : null;
    }
    readonly property real peak: current ? Math.max(0, ...current.windows.map(w => w.percent)) : 0
    readonly property real barTextSize: Theme.barTextSize(barThickness, barConfig?.fontScale, barConfig?.maximizeWidgetText)
    readonly property bool failed: !current || !!current.error

    function percentColor(p) {
        if (p >= 80)
            return Theme.error;
        if (p >= 50)
            return Theme.warning;
        return Theme.surfaceText;
    }

    function windowLabel(limit) {
        if (limit.kind === "session")
            return "5h";
        if (limit.kind === "weekly_all")
            return "week";
        const scope = limit.scope && limit.scope.model && limit.scope.model.display_name;
        return (scope || limit.kind) + " week";
    }

    function formatReset(iso) {
        if (!iso)
            return "";
        const when = new Date(iso);
        const mins = Math.round((when - new Date()) / 60000);
        if (mins <= 0)
            return "now";
        if (mins < 60)
            return "in " + mins + "m";
        if (mins < 24 * 60)
            return "in " + Math.floor(mins / 60) + "h " + (mins % 60) + "m";
        return Qt.formatDateTime(when, "ddd HH:mm");
    }

    function parse(text) {
        const report = JSON.parse(text).claude || {};
        const result = [];
        for (const name in report) {
            const entry = report[name];
            const profiles = entry.profiles || {};
            const active = Object.values(profiles).some(p => p.source && p.source !== "saved");
            const usage = entry.usage || {};
            let windows = (usage.limits || []).filter(l => typeof l.percent === "number").map(l => ({
                        kind: l.kind,
                        label: windowLabel(l),
                        percent: l.percent,
                        resetsAt: l.resets_at
                    }));
            if (!windows.length) {
                // Older response shape without `limits`.
                if (usage.five_hour)
                    windows.push({ kind: "session", label: "5h", percent: usage.five_hour.utilization, resetsAt: usage.five_hour.resets_at });
                if (usage.seven_day)
                    windows.push({ kind: "weekly_all", label: "week", percent: usage.seven_day.utilization, resetsAt: usage.seven_day.resets_at });
            }
            result.push({ name: name, active: active, error: entry.error || "", windows: windows });
        }
        result.sort((a, b) => (b.active - a.active) || a.name.localeCompare(b.name));
        return result;
    }

    function refresh() {
        if (!fetcher.running)
            fetcher.running = true;
    }

    Process {
        id: fetcher
        // DMS's environment may lack ~/.local/bin and the uv the script needs.
        command: ["sh", "-c", "PATH=\"$HOME/.local/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH\" exec k-ai-auth claude usage --json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.accounts = root.parse(text);
                    root.lastError = "";
                    root.lastUpdate = new Date();
                } catch (e) {
                    root.lastError = "could not parse k-ai-auth output";
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.lastError = text.trim().split("\n").pop();
            }
        }
    }

    Timer {
        interval: root.pollMs
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    pillRightClickAction: () => root.refresh()

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            DankIcon {
                name: "speed"
                size: root.iconSize
                color: root.failed ? Theme.error : root.percentColor(root.peak)
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: root.barTextSize
                color: Theme.surfaceText
                visible: !root.failed
                textFormat: Text.StyledText
                text: {
                    const parts = [];
                    if (root.session)
                        parts.push("5h <font color='" + root.percentColor(root.session.percent) + "'>" + Math.round(root.session.percent) + "%</font>");
                    if (root.weekly)
                        parts.push("wk <font color='" + root.percentColor(root.weekly.percent) + "'>" + Math.round(root.weekly.percent) + "%</font>");
                    return parts.join(" · ") || "–";
                }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: root.barTextSize
                color: Theme.error
                visible: root.failed
                text: "!"
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: 0

            DankIcon {
                name: "speed"
                size: root.iconSize
                color: root.failed ? Theme.error : root.percentColor(root.peak)
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: root.barTextSize
                color: root.percentColor(root.peak)
                text: root.failed ? "!" : Math.round(root.peak) + "%"
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            headerText: "Claude usage"
            detailsText: root.lastError ? root.lastError : (root.lastUpdate.getTime() > 0 ? "Updated " + Qt.formatDateTime(root.lastUpdate, "HH:mm") + " · right-click the bar to refresh" : "Loading…")

            Column {
                width: parent.width
                spacing: Theme.spacingL

                Repeater {
                    model: root.accounts

                    Column {
                        required property var modelData
                        width: parent.width
                        spacing: Theme.spacingXS

                        StyledText {
                            text: modelData.name + (modelData.active ? "  (active)" : "")
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Medium
                            color: modelData.active ? Theme.primary : Theme.surfaceText
                        }

                        StyledText {
                            visible: !!modelData.error
                            text: modelData.error
                            color: Theme.error
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.Wrap
                            width: parent.width
                        }

                        Repeater {
                            model: modelData.windows

                            Item {
                                required property var modelData
                                width: parent.width
                                height: Math.max(label.implicitHeight, pct.implicitHeight)

                                StyledText {
                                    id: label
                                    text: modelData.label
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                StyledText {
                                    id: pct
                                    anchors.right: reset.left
                                    anchors.rightMargin: Theme.spacingM
                                    text: Math.round(modelData.percent) + "%"
                                    color: root.percentColor(modelData.percent)
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }

                                StyledText {
                                    id: reset
                                    anchors.right: parent.right
                                    width: 110
                                    horizontalAlignment: Text.AlignRight
                                    text: root.formatReset(modelData.resetsAt)
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    popoutWidth: 360
    popoutHeight: 320
}
