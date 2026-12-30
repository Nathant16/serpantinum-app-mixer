import QtQuick
import QtQuick.Layouts
import qs
import qs.reusables
import qs.sdk

PanelTab {
    id: root

    readonly property var main: plugin ? plugin.main : null
    readonly property var audioApi: (plugin && plugin.audio) ? plugin.audio : null
    readonly property bool hasAudioPermission: {
        let p = root.plugin;
        if (!p || !p.permissions || !p.permissions.has) return false;
        return p.permissions.has("audio") === true;
    }
    readonly property bool canExec: root.main ? root.main.canExec === true : false

    readonly property bool allowBoost: root.plugin ? root.plugin.setting("allow_boost", true) === true : true
    readonly property bool showDetails: root.plugin ? root.plugin.setting("show_details", true) === true : true
    readonly property bool separateStreams: root.plugin ? root.plugin.setting("separate_streams", true) !== false : true
    readonly property int maxVolume: root.allowBoost ? 150 : 100

    readonly property var apps: {
        if (!root.hasAudioPermission || !root.audioApi) return [];
        let list = root.audioApi.apps;
        return Array.isArray(list) ? list : [];
    }
    readonly property var sinks: {
        if (!root.hasAudioPermission || !root.audioApi) return [];
        let list = root.audioApi.sinks;
        if (!Array.isArray(list)) return [];
        let out = [];
        for (let i = 0; i < list.length; i++) {
            let sink = list[i];
            if (!sink) continue;
            let props = sink.properties ? sink.properties : ({});
            let name = String(sink.name || props["node.name"] || "");
            let desc = String(sink.description || props["device.description"] || "");
            if (name === "serpantinum_sink" || name.indexOf("serpantinum_") === 0) continue;
            if (desc === "Serpantinum") continue;
            out.push(sink);
        }
        return out;
    }
    readonly property var defaultSink: (root.audioApi && root.audioApi.sink) ? root.audioApi.sink : (root.sinks.length > 0 ? root.sinks[0] : null)
    readonly property bool canRoute: root.canExec && root.main !== null && root.main.pactlMissing !== true && root.main.routeAvailable === true && root.sinks.length > 1
    readonly property var groups: root.buildGroups()
    readonly property int totalStreams: root.apps.length
    readonly property int totalGroups: root.groups.length
    readonly property bool hasUnmuted: {
        let list = root.apps;
        for (let i = 0; i < list.length; i++) {
            let audio = list[i] && list[i].audio ? list[i].audio : null;
            if (audio && audio.muted !== true) return true;
        }
        return false;
    }

    function s(v) {
        return Scaler.s(v);
    }

    function tr(key, fallback) {
        return (root.plugin && root.plugin.t) ? root.plugin.t(key, fallback) : fallback;
    }

    function replace(text, key, value) {
        return String(text).split("{" + key + "}").join(String(value));
    }

    function propsOf(node) {
        return (node && node.properties) ? node.properties : ({});
    }

    function appDisplayName(node) {
        let p = root.propsOf(node);
        let name = p["application.name"] || p["application.process.binary"] || (node ? node.name : "") || (node ? node.description : "");
        return name && String(name).trim() !== "" ? String(name) : root.tr("mixer.stream_fallback", "Audio stream");
    }

    function streamTitle(node) {
        let p = root.propsOf(node);
        let title = p["media.name"] || p["window.title"] || p["media.role"] || "";
        return String(title || "").trim();
    }

    function groupKeyFor(node) {
        let p = root.propsOf(node);
        let key = p["application.name"] || p["application.process.binary"] || (node ? node.name : "") || p["media.name"] || "stream";
        return String(key).toLowerCase();
    }

    function iconSourceFor(node) {
        let p = root.propsOf(node);
        let candidates = [
            p["application.icon_name"],
            p["application.name"],
            p["application.process.binary"],
            p["node.name"],
            node ? node.name : ""
        ];
        for (let i = 0; i < candidates.length; i++) {
            let candidate = String(candidates[i] || "").trim();
            if (candidate === "") continue;
            try {
                let id = AppMatcher.resolve(candidate);
                let entry = id !== "" ? AppMatcher.entry(id) : null;
                if (entry && entry.icon) {
                    let src = AppMatcher.iconSource(String(entry.icon));
                    if (src !== "") return src;
                }
                let direct = AppMatcher.iconSource(candidate);
                if (direct !== "") return direct;
            } catch (e) {}
        }
        return "";
    }

    function buildGroups() {
        let list = root.apps;
        let map = {};
        let order = [];
        for (let i = 0; i < list.length; i++) {
            let node = list[i];
            if (!node) continue;
            let key = root.groupKeyFor(node);
            let group = map[key];
            if (!group) {
                group = {
                    "key": key,
                    "name": root.appDisplayName(node),
                    "iconSource": root.iconSourceFor(node),
                    "nodes": []
                };
                map[key] = group;
                order.push(group);
            }
            group.nodes.push(node);
        }
        return order;
    }

    function streamSerial(node) {
        let p = root.propsOf(node);
        let value = p["object.serial"];
        if (value === undefined || value === null || String(value) === "") value = node ? node.id : "";
        return String(value === undefined || value === null ? "" : value);
    }

    function sinkSerial(sink) {
        if (!sink) return "";
        let p = root.propsOf(sink);
        let value = p["object.serial"];
        if (value === undefined || value === null || String(value) === "") value = sink.id !== undefined ? sink.id : "";
        return String(value === undefined || value === null ? "" : value);
    }

    function sinkLabel(sink) {
        if (!sink) return root.tr("mixer.output_unknown", "Unknown output");
        let p = root.propsOf(sink);
        let label = p["device.description"] || sink.description || p["node.description"] || p["node.nick"] || sink.name || p["node.name"] || "";
        return label !== "" ? String(label) : root.tr("mixer.output_unknown", "Unknown output");
    }

    function currentSinkIndex(node) {
        let revision = root.main ? Number(root.main.routeRevision || 0) : 0;
        let serial = root.streamSerial(node);
        let mapped = root.main ? Number(root.main.sinkForStream(serial)) : -1;
        if (revision >= 0 && mapped >= 0) return mapped;
        let def = root.defaultSink;
        if (def) return Number(root.sinkSerial(def));
        return -1;
    }

    function currentSink(node) {
        let serial = root.currentSinkIndex(node);
        for (let i = 0; i < root.sinks.length; i++) {
            if (Number(root.sinkSerial(root.sinks[i])) === Number(serial)) return root.sinks[i];
        }
        return root.defaultSink ? root.defaultSink : (root.sinks.length > 0 ? root.sinks[0] : null);
    }

    function streamRoutedAway(node) {
        if (!root.main) return false;
        let mapped = Number(root.main.sinkForStream(root.streamSerial(node)));
        if (!isFinite(mapped) || mapped < 0) return false;
        let def = root.defaultSink;
        if (!def) return false;
        if (mapped === Number(root.sinkSerial(def))) return false;
        for (let i = 0; i < root.sinks.length; i++) {
            if (Number(root.sinkSerial(root.sinks[i])) === mapped) return true;
        }
        return false;
    }

    function cycleSink(node) {
        if (!root.canRoute || !root.main || root.main.routeBusy) return;
        let current = root.currentSink(node);
        let currentPos = -1;
        for (let i = 0; i < root.sinks.length; i++) {
            if (current && Number(root.sinkSerial(root.sinks[i])) === Number(root.sinkSerial(current))) {
                currentPos = i;
                break;
            }
        }
        let nextIndex = currentPos >= 0 ? (currentPos + 1) % root.sinks.length : 0;
        let sink = root.sinks[nextIndex];
        if (!sink) return;
        root.main.moveStream(root.streamSerial(node), root.sinkSerial(sink), null);
    }

    function toggleStreamMute(node) {
        if (!node || !node.audio) return;
        node.audio.muted = !node.audio.muted;
    }

    function setStreamVolume(node, percent) {
        if (!node || !node.audio) return;
        let pct = Math.max(0, Math.min(root.maxVolume, Math.round(Number(percent) || 0)));
        if (pct > 0 && node.audio.muted === true) node.audio.muted = false;
        node.audio.volume = pct / 100.0;
    }

    function groupVolume(group) {
        let nodes = group && group.nodes ? group.nodes : [];
        let sum = 0;
        let count = 0;
        for (let i = 0; i < nodes.length; i++) {
            let audio = nodes[i] && nodes[i].audio ? nodes[i].audio : null;
            if (!audio) continue;
            sum += Number(audio.volume || 0) * 100;
            count += 1;
        }
        return count > 0 ? Math.round(sum / count) : 0;
    }

    function setGroupVolume(group, percent) {
        if (!group || !group.nodes) return;
        let pct = Math.max(0, Math.min(root.maxVolume, Math.round(Number(percent) || 0)));
        for (let i = 0; i < group.nodes.length; i++) root.setStreamVolume(group.nodes[i], pct);
    }

    function groupStreamTitles(group) {
        let nodes = group && group.nodes ? group.nodes : [];
        let titles = [];
        for (let i = 0; i < nodes.length; i++) {
            let title = root.streamTitle(nodes[i]);
            if (title !== "") titles.push(title);
        }
        return titles.join(" • ");
    }

    function groupSink(group) {
        let nodes = group && group.nodes ? group.nodes : [];
        if (nodes.length === 0) return null;
        let first = root.currentSink(nodes[0]);
        if (!first) return null;
        let key = String(root.sinkSerial(first));
        for (let i = 1; i < nodes.length; i++) {
            let sink = root.currentSink(nodes[i]);
            if (!sink || String(root.sinkSerial(sink)) !== key) return null;
        }
        return first;
    }

    function groupSinkCount(group) {
        let nodes = group && group.nodes ? group.nodes : [];
        let seen = {};
        let count = 0;
        for (let i = 0; i < nodes.length; i++) {
            let sink = root.currentSink(nodes[i]);
            if (!sink) continue;
            let key = String(root.sinkSerial(sink));
            if (seen[key] !== true) {
                seen[key] = true;
                count += 1;
            }
        }
        return count;
    }

    function groupOutputLabel(group) {
        let nodes = group && group.nodes ? group.nodes : [];
        if (nodes.length === 0) {
            return root.replace(root.tr("mixer.output", "Output: {sink}"), "sink", root.tr("mixer.output_unknown", "Unknown output"));
        }
        let sink = root.groupSink(group);
        if (sink) {
            return root.replace(root.tr("mixer.output", "Output: {sink}"), "sink", root.sinkLabel(sink));
        }
        let count = root.groupSinkCount(group);
        if (count <= 1) {
            let fallback = root.currentSink(nodes[0]);
            if (fallback) {
                return root.replace(root.tr("mixer.output", "Output: {sink}"), "sink", root.sinkLabel(fallback));
            }
        }
        return root.replace(root.tr("mixer.output_multiple", "Outputs: {n}"), "n", String(Math.max(count, 2)));
    }

    function groupRoutedAway(group) {
        if (!root.groupSink(group)) return false;
        let nodes = group && group.nodes ? group.nodes : [];
        return nodes.length > 0 ? root.streamRoutedAway(nodes[0]) : false;
    }

    function moveGroupToSink(group, sink) {
        if (!group || !sink || !root.main) return;
        let nodes = group.nodes || [];
        function moveNext(index) {
            if (index >= nodes.length) return;
            root.main.moveStream(root.streamSerial(nodes[index]), root.sinkSerial(sink), function(ok) {
                if (ok === true) moveNext(index + 1);
            });
        }
        moveNext(0);
    }

    function cycleGroupSink(group) {
        if (!root.canRoute || !root.main || root.main.routeBusy) return;
        let nodes = group && group.nodes ? group.nodes : [];
        if (nodes.length === 0) return;
        let current = root.groupSink(group);
        if (!current) current = root.currentSink(nodes[0]);
        let currentPos = -1;
        for (let i = 0; i < root.sinks.length; i++) {
            if (current && Number(root.sinkSerial(root.sinks[i])) === Number(root.sinkSerial(current))) {
                currentPos = i;
                break;
            }
        }
        let nextIndex = currentPos >= 0 ? (currentPos + 1) % root.sinks.length : 0;
        let sink = root.sinks[nextIndex];
        if (!sink) return;
        root.moveGroupToSink(group, sink);
    }

    function groupIsMuted(group) {
        if (!group || !group.nodes || group.nodes.length === 0) return false;
        for (let i = 0; i < group.nodes.length; i++) {
            let audio = group.nodes[i] && group.nodes[i].audio ? group.nodes[i].audio : null;
            if (audio && audio.muted !== true) return false;
        }
        return true;
    }

    function toggleGroupMute(group) {
        if (!group || !group.nodes) return;
        let mute = !root.groupIsMuted(group);
        for (let i = 0; i < group.nodes.length; i++) {
            let audio = group.nodes[i] && group.nodes[i].audio ? group.nodes[i].audio : null;
            if (audio) audio.muted = mute;
        }
    }

    function toggleAllMute() {
        let mute = root.hasUnmuted === true;
        let list = root.apps;
        for (let i = 0; i < list.length; i++) {
            let audio = list[i] && list[i].audio ? list[i].audio : null;
            if (audio) audio.muted = mute;
        }
    }

    function refreshRoutes() {
        if (!root.canExec || !root.main || root.main.canExec !== true) return;
        if (root.main.pactlMissing === true) return;
        if (root.apps.length === 0 || root.sinks.length <= 1) return;
        root.main.refreshRoutes(null);
    }

    onActiveChanged: {
        if (root.main) root.main.clearRouteError();
        if (root.active) root.refreshRoutes();
    }

    onCanExecChanged: {
        if (!root.canExec && root.main) root.main.clearRouteError();
    }

    onAppsChanged: {
        if (root.active && root.apps.length > 0 && root.sinks.length > 1 && root.main && root.main.pactlMissing !== true) routeDebounce.restart();
    }

    onSinksChanged: {
        if (root.active) root.refreshRoutes();
    }

    Timer {
        id: routeDebounce
        interval: 250
        repeat: false
        onTriggered: if (root.active) root.refreshRoutes()
    }

    Timer {
        id: routeSyncTimer
        interval: 1500
        repeat: true
        running: root.active
            && root.hasAudioPermission
            && root.canExec
            && root.apps.length > 0
            && root.sinks.length > 1
            && root.main !== null
            && root.main.pactlMissing !== true
        onTriggered: root.refreshRoutes()
    }

    // Missing audio permission -----------------------------------------------------
    Item {
        anchors.fill: parent
        visible: !root.hasAudioPermission

        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - root.s(32)
            spacing: root.s(8)

            PluginIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "󰕾"
                font.pixelSize: root.s(28)
                color: ThemeBackend.surface2
            }
            PluginText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("mixer.permission_title", "Audio permission required")
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: ThemeBackend.text
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(13)
                font.weight: Font.Bold
            }
            PluginText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("mixer.permission_desc", "Allow the audio permission for App Mixer to list apps and change their volume.")
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: ThemeBackend.subtext0
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(11)
            }
        }
    }

    // Main mixer content -----------------------------------------------------------
    ColumnLayout {
        anchors.fill: parent
        visible: root.hasAudioPermission
        spacing: root.s(10)

        RowLayout {
            Layout.fillWidth: true
            spacing: root.s(8)
            visible: root.groups.length > 0

            PluginText {
                Layout.fillWidth: true
                text: {
                    let text = root.tr("mixer.summary", "{apps} apps • {streams} streams");
                    text = root.replace(text, "apps", String(root.totalGroups));
                    text = root.replace(text, "streams", String(root.totalStreams));
                    return text;
                }
                textFormat: Text.PlainText
                color: ThemeBackend.subtext0
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(11)
                elide: Text.ElideRight
            }

            ClickButton {
                implicitHeight: root.s(28)
                horizontalPadding: root.s(10)
                cornerRadius: ThemeBackend.borderRadius
                buttonText: root.hasUnmuted
                    ? root.tr("mixer.mute_all", "Mute all")
                    : root.tr("mixer.unmute_all", "Unmute all")
                buttonIcon: root.hasUnmuted ? "󰖁" : "󰕾"
                iconFontSize: root.s(13)
                textFontSize: root.s(11)
                accentColor: ThemeBackend.surface1
                textColor: ThemeBackend.text
                onClicked: root.toggleAllMute()
            }
        }

        PluginText {
            Layout.fillWidth: true
            visible: root.main !== null && root.main.routeError !== ""
            text: root.tr("mixer.route_failed", "Could not move the stream to another output.")
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: ThemeBackend.red
            font.family: ThemeBackend.fontFamily
            font.pixelSize: root.s(10)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: appList
                anchors.fill: parent
                clip: true
                spacing: root.s(10)
                model: root.groups
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: Math.round(root.s(120))

                add: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
                }

                delegate: Rectangle {
                    id: groupCard

                    required property var modelData
                    readonly property var group: modelData
                    readonly property bool groupMuted: {
                        let nodes = group ? group.nodes : [];
                        if (!nodes || nodes.length === 0) return false;
                        for (let i = 0; i < nodes.length; i++) {
                            let audio = nodes[i] && nodes[i].audio ? nodes[i].audio : null;
                            if (audio && audio.muted !== true) return false;
                        }
                        return true;
                    }
                    readonly property int groupVol: root.groupVolume(group)

                    width: appList.width
                    height: cardColumn.implicitHeight + root.s(24)
                    radius: Math.min(ThemeBackend.borderRadius, root.s(24))
                    color: cardGlass.active ? "transparent" : ThemeBackend.surface0

                    GlassFill {
                        id: cardGlass
                        anchors.fill: parent
                        radius: parent.radius
                        tintColor: ThemeBackend.surface0
                        tintAmount: 0.3
                    }

                    ColumnLayout {
                        id: cardColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: root.s(12)
                        anchors.rightMargin: root.s(12)
                        anchors.topMargin: root.s(11)
                        spacing: root.s(10)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.s(10)

                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: root.s(34)
                                implicitHeight: root.s(34)
                                radius: Math.min(ThemeBackend.borderRadius, root.s(10))
                                color: Qt.alpha(ThemeBackend.surface1, 0.85)

                                Image {
                                    id: appIcon
                                    anchors.fill: parent
                                    anchors.margins: root.s(5)
                                    source: group.iconSource ? String(group.iconSource) : ""
                                    sourceSize: Qt.size(Math.ceil(root.s(36)), Math.ceil(root.s(36)))
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                    visible: status === Image.Ready && !AppMatcher.iconMissing(appIcon)
                                }

                                PluginText {
                                    anchors.centerIn: parent
                                    visible: !appIcon.visible
                                    text: {
                                        let name = String(group.name || "").trim();
                                        return name !== "" ? name.charAt(0).toUpperCase() : "󰎆";
                                    }
                                    textFormat: Text.PlainText
                                    color: ThemeBackend.text
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: root.s(15)
                                    font.weight: Font.Bold
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: root.s(1)

                                PluginText {
                                    Layout.fillWidth: true
                                    text: String(group.name || "")
                                    textFormat: Text.PlainText
                                    color: ThemeBackend.text
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: root.s(13)
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }

                                PluginText {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: {
                                        let nodes = group ? group.nodes : [];
                                        if (nodes.length > 1) {
                                            return root.replace(root.tr("mixer.streams_count", "{n} streams"), "n", String(nodes.length));
                                        }
                                        if (!root.showDetails) return "";
                                        let title = nodes.length > 0 ? root.streamTitle(nodes[0]) : "";
                                        return title;
                                    }
                                    textFormat: Text.PlainText
                                    color: ThemeBackend.subtext0
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: root.s(10.5)
                                    elide: Text.ElideRight
                                }
                            }

                            IconButton {
                                visible: root.separateStreams && group && group.nodes && group.nodes.length > 1
                                Layout.alignment: Qt.AlignVCenter
                                size: root.s(28)
                                cornerRadius: root.s(8)
                                buttonIcon: groupCard.groupMuted ? "󰖁" : "󰕾"
                                iconFontSize: root.s(14)
                                accentColor: ThemeBackend.surface1
                                textColor: groupCard.groupMuted ? ThemeBackend.overlay0 : ThemeBackend.subtext0
                                onClicked: root.toggleGroupMute(groupCard.group)
                            }
                        }

                        Repeater {
                            model: root.separateStreams && groupCard.group ? groupCard.group.nodes : []

                            delegate: ColumnLayout {
                                id: streamRow
                                required property var modelData
                                readonly property var stream: modelData
                                readonly property int streamVol: stream && stream.audio ? Math.round(Number(stream.audio.volume || 0) * 100) : 0
                                readonly property bool streamMute: stream && stream.audio ? stream.audio.muted === true : false
                                readonly property string title: root.streamTitle(stream)
                                readonly property var currentSink: root.currentSink(stream)
                                readonly property bool routedAway: root.streamRoutedAway(stream)
                                readonly property string outputLabel: root.replace(root.tr("mixer.output", "Output: {sink}"), "sink", root.sinkLabel(root.currentSink(stream)))

                                Layout.fillWidth: true
                                spacing: root.s(5)

                                PluginText {
                                    Layout.fillWidth: true
                                    visible: streamRow.title !== "" && root.showDetails && groupCard.group && groupCard.group.nodes && groupCard.group.nodes.length > 1
                                    text: streamRow.title
                                    textFormat: Text.PlainText
                                    color: ThemeBackend.subtext0
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: root.s(10.5)
                                    elide: Text.ElideRight
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: root.s(10)

                                    IconButton {
                                        Layout.alignment: Qt.AlignVCenter
                                        size: root.s(24)
                                        cornerRadius: root.s(8)
                                        buttonIcon: (streamRow.streamMute || streamRow.streamVol === 0) ? "󰖁" : (streamRow.streamVol > 50 ? "󰕾" : "󰖀")
                                        iconFontSize: root.s(14)
                                        accentColor: ThemeBackend.surface1
                                        textColor: isHoveredOrHighlighted ? ThemeBackend.text : (streamRow.streamMute ? ThemeBackend.overlay0 : ThemeBackend.subtext0)
                                        onClicked: root.toggleStreamMute(streamRow.stream)
                                    }

                                    Draggable {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: root.s(16)
                                        Layout.alignment: Qt.AlignVCenter
                                        from: 0.0
                                        to: root.maxVolume
                                        value: streamRow.streamVol
                                        backgroundColor: ThemeBackend.surface1
                                        accentColor: streamRow.streamMute ? ThemeBackend.surface2 : ThemeBackend.green
                                        gradColor1: streamRow.streamMute ? ThemeBackend.surface2 : ThemeBackend.green
                                        gradColor2: streamRow.streamMute ? ThemeBackend.surface2 : Qt.lighter(ThemeBackend.green, 1.05)
                                        gradColor3: streamRow.streamMute ? ThemeBackend.surface2 : Qt.lighter(ThemeBackend.green, 1.10)
                                        cornerRadius: root.s(5)
                                        handleSize: root.s(18)
                                        handleColor: streamRow.streamMute ? ThemeBackend.overlay0 : Qt.lighter(ThemeBackend.green, 1.15)
                                        handleHoverColor: streamRow.streamMute ? ThemeBackend.subtext0 : Qt.lighter(ThemeBackend.green, 1.5)
                                        handleDragColor: streamRow.streamMute ? ThemeBackend.text : Qt.lighter(ThemeBackend.green, 1.45)
                                        handleBorderColor: Qt.rgba(0, 0, 0, 0.2)
                                        onMoved: function(value) {
                                            root.setStreamVolume(streamRow.stream, value);
                                        }
                                    }

                                    PluginText {
                                        Layout.preferredWidth: root.s(38)
                                        Layout.alignment: Qt.AlignVCenter
                                        horizontalAlignment: Text.AlignRight
                                        text: streamRow.streamVol + "%"
                                        textFormat: Text.PlainText
                                        color: ThemeBackend.subtext0
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: root.s(11)
                                        font.weight: Font.Bold
                                    }
                                }

                                ClickButton {
                                    id: outputPill
                                    visible: root.canRoute
                                    implicitHeight: root.s(22)
                                    horizontalPadding: root.s(8)
                                    cornerRadius: root.s(6)
                                    buttonIcon: "󰓃"
                                    iconFontSize: root.s(11)
                                    buttonText: streamRow.outputLabel
                                    textFontSize: root.s(9.5)
                                    maxTextWidth: root.s(260)
                                    accentColor: streamRow.routedAway
                                        ? Qt.alpha(ThemeBackend.mauve, 0.28)
                                        : ThemeBackend.surface1
                                    textColor: streamRow.routedAway ? ThemeBackend.text : ThemeBackend.subtext0
                                    onClicked: root.cycleSink(streamRow.stream)
                                }
                            }
                        }

                        ColumnLayout {
                            visible: !root.separateStreams
                            Layout.fillWidth: true
                            spacing: root.s(5)

                            PluginText {
                                Layout.fillWidth: true
                                visible: root.showDetails && groupCard.group && groupCard.group.nodes && groupCard.group.nodes.length > 1 && text !== ""
                                text: root.groupStreamTitles(groupCard.group)
                                textFormat: Text.PlainText
                                color: ThemeBackend.subtext0
                                font.family: ThemeBackend.fontFamily
                                font.pixelSize: root.s(10.5)
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.s(10)

                                IconButton {
                                    Layout.alignment: Qt.AlignVCenter
                                    size: root.s(24)
                                    cornerRadius: root.s(8)
                                    buttonIcon: (groupCard.groupMuted || groupCard.groupVol === 0) ? "󰖁" : (groupCard.groupVol > 50 ? "󰕾" : "󰖀")
                                    iconFontSize: root.s(14)
                                    accentColor: ThemeBackend.surface1
                                    textColor: isHoveredOrHighlighted ? ThemeBackend.text : (groupCard.groupMuted ? ThemeBackend.overlay0 : ThemeBackend.subtext0)
                                    onClicked: root.toggleGroupMute(groupCard.group)
                                }

                                Draggable {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: root.s(16)
                                    Layout.alignment: Qt.AlignVCenter
                                    from: 0.0
                                    to: root.maxVolume
                                    value: groupCard.groupVol
                                    backgroundColor: ThemeBackend.surface1
                                    accentColor: groupCard.groupMuted ? ThemeBackend.surface2 : ThemeBackend.green
                                    gradColor1: groupCard.groupMuted ? ThemeBackend.surface2 : ThemeBackend.green
                                    gradColor2: groupCard.groupMuted ? ThemeBackend.surface2 : Qt.lighter(ThemeBackend.green, 1.05)
                                    gradColor3: groupCard.groupMuted ? ThemeBackend.surface2 : Qt.lighter(ThemeBackend.green, 1.10)
                                    cornerRadius: root.s(5)
                                    handleSize: root.s(18)
                                    handleColor: groupCard.groupMuted ? ThemeBackend.overlay0 : Qt.lighter(ThemeBackend.green, 1.15)
                                    handleHoverColor: groupCard.groupMuted ? ThemeBackend.subtext0 : Qt.lighter(ThemeBackend.green, 1.5)
                                    handleDragColor: groupCard.groupMuted ? ThemeBackend.text : Qt.lighter(ThemeBackend.green, 1.45)
                                    handleBorderColor: Qt.rgba(0, 0, 0, 0.2)
                                    onMoved: function(value) {
                                        root.setGroupVolume(groupCard.group, value);
                                    }
                                }

                                PluginText {
                                    Layout.preferredWidth: root.s(38)
                                    Layout.alignment: Qt.AlignVCenter
                                    horizontalAlignment: Text.AlignRight
                                    text: groupCard.groupVol + "%"
                                    textFormat: Text.PlainText
                                    color: ThemeBackend.subtext0
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: root.s(11)
                                    font.weight: Font.Bold
                                }
                            }

                            ClickButton {
                                visible: root.canRoute
                                implicitHeight: root.s(22)
                                horizontalPadding: root.s(8)
                                cornerRadius: root.s(6)
                                buttonIcon: "󰓃"
                                iconFontSize: root.s(11)
                                buttonText: root.groupOutputLabel(groupCard.group)
                                textFontSize: root.s(9.5)
                                maxTextWidth: root.s(260)
                                accentColor: root.groupRoutedAway(groupCard.group)
                                    ? Qt.alpha(ThemeBackend.mauve, 0.28)
                                    : ThemeBackend.surface1
                                textColor: root.groupRoutedAway(groupCard.group) ? ThemeBackend.text : ThemeBackend.subtext0
                                onClicked: root.cycleGroupSink(groupCard.group)
                            }
                        }
                    }
                }
            }

            Item {
                anchors.fill: parent
                visible: root.groups.length === 0

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - root.s(32)
                    spacing: root.s(8)

                    PluginIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "󰖁"
                        font.pixelSize: root.s(28)
                        color: ThemeBackend.surface2
                    }
                    PluginText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.tr("mixer.no_apps", "No apps playing audio")
                        textFormat: Text.PlainText
                        color: ThemeBackend.overlay0
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: root.s(13)
                    }
                    PluginText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.tr("mixer.no_apps_desc", "Start playing audio in an app and it will appear here.")
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        color: ThemeBackend.subtext0
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: root.s(11)
                    }
                }
            }
        }
    }
}
