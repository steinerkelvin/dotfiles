import QtQuick
import Quickshell.Io
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

// Polls `k-ai-auth claude usage --json` and `k-ai-auth codex usage --json`
// and shows the chosen accounts' 5-hour and weekly limits, each labelled with
// its tool and account name. The two tools are fetched separately, so one
// failing leaves the other's numbers on the bar.
// Left click: details popout, where clicking an account toggles it on the bar.
// Right click: refresh.
PluginComponent {
    id: root

    layerNamespacePlugin: "claude-usage"

    property int pollMs: 5 * 60 * 1000
    readonly property var tools: ["claude", "codex"]
    readonly property var toolTitles: ({ claude: "Claude", codex: "Codex" })
    // Brand marks from Simple Icons (CC0), 24x24 viewBox: Claude's and
    // OpenAI's (for Codex).
    readonly property var toolIconPaths: ({
            claude: "m4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z",
            codex: "M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z"
        })

    // Accounts of one owner share a colour across tools: the group is the
    // display name without a trailing number ("work-1" -> "work").
    readonly property var groupPalette: [Theme.primary, Theme.tertiary, Theme.info, Theme.success]
    readonly property var groups: [...new Set(accounts.map(a => groupOf(a)))].sort()

    function groupOf(a) {
        return displayName(a.name).replace(/[-_ .]*[0-9]+$/, "") || a.name;
    }

    // Short bar tag: the group's alias plus the account number ("mx-1").
    // Aliases are pluginData.groupAliases ({ group: alias }) in the local
    // plugin_settings.json, so account names stay out of this public file.
    // A group without one gets its shortest prefix no other group shares.
    readonly property var groupAliases: (pluginData && pluginData.groupAliases) || ({})

    function groupAlias(group) {
        if (groupAliases[group])
            return groupAliases[group];
        const others = groups.filter(g => g !== group);
        for (let n = 1; n < group.length; n++) {
            const prefix = group.slice(0, n);
            if (!others.some(g => g.startsWith(prefix)))
                return prefix;
        }
        return group;
    }

    function tagOf(a) {
        const number = displayName(a.name).match(/[0-9]+$/);
        return groupAlias(groupOf(a)) + (number ? "-" + number[0] : "");
    }

    function groupColor(a) {
        const i = groups.indexOf(groupOf(a));
        return groupPalette[Math.max(0, i) % groupPalette.length];
    }

    // A tool's mark as an SVG, filled with one colour so it follows the theme.
    component BrandIcon: Image {
        property string tool
        property color color: Theme.surfaceVariantText
        property real size: root.barTextSize
        width: size
        height: size
        sourceSize: Qt.size(size * 2, size * 2)
        smooth: true
        source: "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path fill='" + color + "' d='" + (root.toolIconPaths[tool] || "") + "'/></svg>")
    }
    // Per tool: [{ id, tool, name, active, error, windows: [{ kind, label, percent, resetsAt }] }]
    property var byTool: ({ claude: [], codex: [] })
    property var errors: ({ claude: "", codex: "" })
    // Whether each tool's report has been read at least once.
    property var loaded: ({ claude: false, codex: false })
    property date lastUpdate: new Date(0)
    readonly property var accounts: tools.reduce((all, t) => all.concat(byTool[t] || []), [])
    readonly property string lastError: tools.filter(t => errors[t]).map(t => toolTitles[t] + ": " + errors[t]).join("\n")

    // Account ids ("tool:name") picked in the popout, saved in DMS's
    // plugin_settings.json. A bare name is a Claude account picked before
    // Codex was added. Empty means "follow the active account of each tool".
    readonly property var shownIds: ((pluginData && pluginData.shownAccounts) || []).map(n => n.indexOf(":") === -1 ? "claude:" + n : n)
    readonly property var current: tools.map(t => {
        const list = byTool[t] || [];
        return list.find(a => a.active) || list[0] || null;
    }).filter(a => !!a)
    readonly property var shown: {
        if (!shownIds.length)
            return current;
        const picked = accounts.filter(a => shownIds.indexOf(a.id) !== -1);
        if (picked.length)
            return picked;
        // None of the picked accounts is in the reports. Wait while a picked
        // tool's report is still missing, so another tool's account does not
        // stand in for it; once all have loaded the picks are stale, so
        // follow the active accounts.
        const pickedTools = tools.filter(t => shownIds.some(id => id.startsWith(t + ":")));
        return pickedTools.every(t => loaded[t]) ? current : [];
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
        // Claude's per-model limits are weekly too; Codex windows of other
        // lengths ("other") are not, and get their own label in pillText.
        const weeks = a.windows.filter(w => w.kind !== "session" && w.kind !== "other");
        return weeks.length ? weeks.reduce((x, y) => y.percent > x.percent ? y : x) : null;
    }

    function peakOf(a) {
        return Math.max(0, ...a.windows.map(w => w.percent));
    }

    function pctHtml(p) {
        return "<font color='" + percentColor(p) + "'>" + Math.round(p) + "%</font>";
    }

    function pillText(a) {
        const name = "<font color='" + groupColor(a) + "'>" + tagOf(a) + "</font>";
        if (a.error)
            return name + " <font color='" + Theme.error + "'>!</font>";
        const parts = [];
        const s = sessionOf(a);
        const w = weeklyOf(a);
        // 5h and weekly as "6%·36%", a lone weekly bare, a lone 5h labelled;
        // the popout has every label and reset time.
        if (s && w)
            parts.push(pctHtml(s.percent) + "·" + pctHtml(w.percent));
        else if (w)
            parts.push(pctHtml(w.percent));
        else if (s)
            parts.push("5h " + pctHtml(s.percent));
        for (const o of a.windows.filter(x => x.kind === "other"))
            parts.push(o.label + " " + pctHtml(o.percent));
        return name + " " + (parts.join(" ") || "–");
    }

    function toggleShown(id) {
        // Start from what the bar shows now, so the first click adds to the
        // active accounts instead of replacing them.
        let ids = shownIds.length ? shownIds.slice() : shown.map(a => a.id);
        const i = ids.indexOf(id);
        if (i === -1)
            ids.push(id);
        else
            ids.splice(i, 1);
        pluginService.savePluginData(pluginId, "shownAccounts", ids);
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

    // Codex reports up to two windows by length in seconds, not by kind.
    function codexWindows(usage) {
        const limits = usage.rate_limit || {};
        const result = [];
        for (const key of ["primary_window", "secondary_window"]) {
            const w = limits[key];
            if (!w || typeof w.used_percent !== "number")
                continue;
            const secs = w.limit_window_seconds;
            const kind = secs === 18000 ? "session" : secs === 604800 ? "weekly_all" : "other";
            result.push({
                kind: kind,
                label: kind === "session" ? "5h" : kind === "weekly_all" ? "week" : Math.round(secs / 3600) + "h",
                percent: w.used_percent,
                resetsAt: typeof w.reset_at === "number" ? new Date(w.reset_at * 1000).toISOString() : null
            });
        }
        return result;
    }

    function claudeWindows(usage) {
        const windows = (usage.limits || []).filter(l => typeof l.percent === "number").map(l => ({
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
        return windows;
    }

    function parse(tool, text) {
        const report = JSON.parse(text)[tool] || {};
        const result = [];
        for (const name in report) {
            const entry = report[name];
            const profiles = entry.profiles || {};
            const active = Object.values(profiles).some(p => p.source && p.source !== "saved");
            const usage = entry.usage || {};
            const windows = tool === "codex" ? codexWindows(usage) : claudeWindows(usage);
            result.push({ id: tool + ":" + name, tool: tool, name: name, active: active, error: entry.error || "", windows: windows });
        }
        result.sort((a, b) => (b.active - a.active) || a.name.localeCompare(b.name));
        return result;
    }

    function setFor(prop, tool, value) {
        const copy = Object.assign({}, root[prop]);
        copy[tool] = value;
        root[prop] = copy;
    }

    function refresh() {
        for (const f of [claudeFetcher, codexFetcher])
            if (!f.running)
                f.running = true;
    }

    component Fetcher: Process {
        id: fetcher
        property string tool
        // DMS's environment may lack ~/.local/bin and the uv the script needs.
        command: ["sh", "-c", "PATH=\"$HOME/.local/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH\" exec k-ai-auth " + tool + " usage --json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.setFor("byTool", fetcher.tool, root.parse(fetcher.tool, text));
                    root.setFor("errors", fetcher.tool, "");
                    root.setFor("loaded", fetcher.tool, true);
                    root.lastUpdate = new Date();
                } catch (e) {
                    root.setFor("errors", fetcher.tool, "could not parse k-ai-auth output");
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.setFor("errors", fetcher.tool, text.trim().split("\n").pop());
            }
        }
    }

    Fetcher {
        id: claudeFetcher
        tool: "claude"
    }

    Fetcher {
        id: codexFetcher
        tool: "codex"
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

            Repeater {
                model: root.failed ? [] : root.shown

                Row {
                    required property var modelData
                    required property int index
                    spacing: Theme.spacingXS
                    leftPadding: index > 0 ? Theme.spacingS : 0
                    anchors.verticalCenter: parent.verticalCenter

                    BrandIcon {
                        tool: modelData.tool
                        color: root.groupColor(modelData)
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: root.barTextSize
                        color: Theme.surfaceText
                        textFormat: Text.StyledText
                        text: root.pillText(modelData)
                    }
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
                visible: root.failed
                text: "!"
            }

            Repeater {
                model: root.failed ? [] : root.shown

                StyledText {
                    required property var modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: root.barTextSize
                    readonly property string tag: (modelData.tool === "codex" ? "X" : "C") + root.tagOf(modelData)
                    color: modelData.error ? Theme.error : root.percentColor(root.peakOf(modelData))
                    text: tag + " " + (modelData.error ? "!" : Math.round(root.peakOf(modelData)))
                }
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            headerText: "AI usage"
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
                            name: root.shownIds.length ? "radio_button_unchecked" : "radio_button_checked"
                            filled: !root.shownIds.length
                            size: Theme.iconSizeSmall
                            color: root.shownIds.length ? Theme.surfaceVariantText : Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StyledText {
                            text: "Follow the active accounts"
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

                // One section per tool, headed by its mark; accounts list by name.
                Repeater {
                    model: root.tools

                    Column {
                        id: section
                        required property string modelData
                        readonly property var accounts: root.byTool[modelData] || []
                        visible: accounts.length > 0 || !!root.errors[modelData]
                        width: parent.width
                        spacing: Theme.spacingM

                        Row {
                            spacing: Theme.spacingS

                            BrandIcon {
                                tool: section.modelData
                                size: Theme.fontSizeLarge
                                color: Theme.surfaceText
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            StyledText {
                                text: root.toolTitles[section.modelData]
                                font.pixelSize: Theme.fontSizeLarge
                                font.weight: Font.Bold
                                color: Theme.surfaceText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Repeater {
                            model: section.accounts

                            Column {
                                required property var modelData
                                width: parent.width
                                spacing: Theme.spacingXS

                                Item {
                                    id: header
                                    readonly property bool onBar: root.shown.some(a => a.id === modelData.id)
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
                                            color: root.groupColor(modelData)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleShown(modelData.id)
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
        }
    }

    popoutWidth: 360
    popoutHeight: 640
}
