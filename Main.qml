import QtQuick
import qs.sdk

// Background bridge for App Mixer: routes streams between PipeWire outputs.
PluginMain {
    id: root

    readonly property bool canExec: {
        let p = root.plugin;
        if (!p || !p.permissions || !p.permissions.has) return false;
        return p.permissions.has("exec");
    }

    property bool routesLoading: false
    property bool routeAvailable: false
    property bool routeBusy: false
    property bool pactlMissing: false
    property int routeRevision: 0
    property var streamSinks: ({})
    property string routeError: ""

    function refreshRoutes(cb) {
        if (!root.canExec || root.pactlMissing) {
            root.routeAvailable = false;
            if (cb) cb(false);
            return;
        }
        if (root.routesLoading) {
            if (cb) cb(root.routeAvailable);
            return;
        }
        root.routesLoading = true;
        root.plugin.exec(["pactl", "--format=json", "list", "sink-inputs"], function(code, out, err) {
            root.routesLoading = false;
            if (code !== 0) {
                if (code === -1) root.pactlMissing = true;
                root.routeAvailable = false;
                if (cb) cb(false);
                return;
            }
            root.pactlMissing = false;
            try {
                let list = JSON.parse(String(out || "").trim());
                if (!Array.isArray(list)) {
                    root.routeAvailable = false;
                    if (cb) cb(false);
                    return;
                }
                let map = {};
                for (let i = 0; i < list.length; i++) {
                    let item = list[i];
                    if (item && item.index !== undefined && item.sink !== undefined) {
                        map[String(item.index)] = Number(item.sink);
                    }
                }
                root.streamSinks = map;
                root.routeRevision += 1;
                root.routeAvailable = true;
            } catch (e) {
                root.routeAvailable = false;
            }
            if (cb) cb(root.routeAvailable);
        });
    }

    function moveStream(serial, sink, cb) {
        if (!root.canExec) {
            root.routeError = "permission";
            if (cb) cb(false);
            return;
        }
        if (root.routeBusy) {
            if (cb) cb(false);
            return;
        }
        if (root.pactlMissing) {
            root.routeError = "pactl is not installed";
            if (cb) cb(false);
            return;
        }
        root.routeBusy = true;
        root.routeError = "";
        root.plugin.exec(["pactl", "move-sink-input", String(serial), String(sink)], function(code, out, err) {
            root.routeBusy = false;
            if (code !== 0) {
                if (code === -1) root.pactlMissing = true;
                root.routeError = String(err || out || "move failed").trim().slice(0, 160);
                if (root.plugin && root.plugin.log) root.plugin.log.warn("Could not move audio stream: " + root.routeError);
                if (cb) cb(false);
                return;
            }
            root.refreshRoutes(function() {
                if (cb) cb(true);
            });
        });
    }

    function sinkForStream(serial) {
        let key = String(serial === undefined || serial === null ? "" : serial);
        let map = root.streamSinks || ({});
        return map[key] !== undefined ? Number(map[key]) : -1;
    }

    function clearRouteError() {
        root.routeError = "";
    }
}
