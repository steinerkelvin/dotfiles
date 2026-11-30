import QtQuick
import Quickshell.Io
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

// Polls `k-ai-auth claude usage --json` and shows the chosen accounts'
// 5-hour and weekly limits, each labelled with its account name.
// Left click: details popout, where clicking an account toggles it on the bar.
// Right click: refresh.
PluginComponent {
    id: root

    layerNamespacePlugin: "claude-usage"

    property int pollMs: 5 * 60 * 1000
    // [{ name, active, error, windows: [{ label, percent, resetsAt }] }]
    property var accounts: []
    property string lastError: ""
    property date lastUpdate: new Date(0)

    // Account names picked in the popout, saved in DMS's plugin_settings.json.
    // Empty means "follow the active account".
    readonly property var shownNames: (pluginData && pluginData.shownAccounts) || []
    readonly property var current: accounts.find(a => a.active) || accounts[0] || null
    readonly property var shown: {
        const picked = accounts.filter(a => shownNames.indexOf(a.name) !== -1);
        return picked.length ? picked : (current ? [current] : []);
    }
    readonly property real peak: Math.max(0, ...shown.map(a => peakOf(a)))
    readonly property real barTextSize: Theme.barTextSize(barThickness, barConfig?.fontScale, barConfig?.maximizeWidgetText)
    readonly property bool failed: !shown.length || shown.every(a => !!a.error)

    // k-ai-auth joins profiles that share one login as "personal, personal-2";
    // show their common prefix ("personal") when they have one.
    function displayName(name) {
        const names = name.split(", ");
        if (names.length < 2)
            return name;
        let prefix = names[0];
        for (const n of names)
            while (!n.startsWith(prefix))
                prefix = prefix.slice(0, -1);
        prefix = prefix.replace(/[-_ .]+$/, "");
        return prefix || name;
    }

    function sessionOf(a) {
        return a.windows.find(w => w.kind === "session") || null;
    }

    function weeklyOf(a) {
        const weeks = a.windows.filter(w => w.kind !== "session");
        return weeks.length ? weeks.reduce((x, y) => y.percent > x.percent ? y : x) : null;
    }

    function peakOf(a) {
        return Math.max(0, ...a.windows.map(w => w.percent));
    }

    function pctHtml(p) {
        return "<font color='" + percentColor(p) + "'>" + Math.round(p) + "%</font>";
    }

    function pillText(a) {
        if (a.error)
            return displayName(a.name) + " <font color='" + Theme.error + "'>!</font>";
        const parts = [];
        const s = sessionOf(a);
        const w = weeklyOf(a);
        if (s)
            parts.push("5h " + pctHtml(s.percent));
        if (w)
            parts.push("wk " + pctHtml(w.percent));
        return displayName(a.name) + " " + (parts.join(" · ") || "–");
    }

    function toggleShown(name) {
        // Start from what the bar shows now, so the first click adds to the
        // active account instead of replacing it.
        let names = shownNames.length ? shownNames.slice() : shown.map(a => a.name);
        const i = names.indexOf(name);
        if (i === -1)
            names.push(name);
        else
            names.splice(i, 1);
        pluginService.savePluginData(pluginId, "shownAccounts", names);
    }

    function followActive() {
        pluginService.savePluginData(pluginId, "shownAccounts", []);
    }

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
                text: root.shown.map(a => root.pillText(a)).join("  |  ")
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
                visible: root.failed
                text: "!"
            }

            Repeater {
                model: root.failed ? [] : root.shown

                StyledText {
                    required property var modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: root.barTextSize
                    readonly property string tag: root.displayName(modelData.name).charAt(0) + root.displayName(modelData.name).replace(/[^0-9]/g, "")
                    color: modelData.error ? Theme.error : root.percentColor(root.peakOf(modelData))
                    text: tag + " " + (modelData.error ? "!" : Math.round(root.peakOf(modelData)))
                }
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

                Item {
                    width: parent.width
                    height: followRow.implicitHeight

                    Row {
                        id: followRow
                        spacing: Theme.spacingS

                        DankIcon {
                            name: root.shownNames.length ? "radio_button_unchecked" : "radio_button_checked"
                            filled: !root.shownNames.length
                            size: Theme.iconSizeSmall
                            color: root.shownNames.length ? Theme.surfaceVariantText : Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StyledText {
                            text: "Follow the active account"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceText
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.followActive()
                    }
                }

                Repeater {
                    model: root.accounts

                    Column {
                        required property var modelData
                        width: parent.width
                        spacing: Theme.spacingXS

                        Item {
                            id: header
                            readonly property bool onBar: root.shown.some(a => a.name === modelData.name)
                            width: parent.width
                            height: headerRow.implicitHeight

                            Row {
                                id: headerRow
                                spacing: Theme.spacingS

                                DankIcon {
                                    name: header.onBar ? "check_box" : "check_box_outline_blank"
                                    filled: header.onBar
                                    size: Theme.iconSizeSmall
                                    color: header.onBar ? Theme.primary : Theme.surfaceVariantText
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    text: root.displayName(modelData.name) + (modelData.active ? "  (active)" : "")
                                    font.pixelSize: Theme.fontSizeMedium
                                    font.weight: Font.Medium
                                    color: modelData.active ? Theme.primary : Theme.surfaceText
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleShown(modelData.name)
                            }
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
    popoutHeight: 420
}
