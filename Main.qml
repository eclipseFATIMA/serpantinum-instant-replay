import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.sdk
import "ReplayHelpers.js" as RH

PluginMain {
    id: root

    readonly property bool canExec: !!(plugin && plugin.permissions && plugin.permissions.has("exec"))
    readonly property string hotkeysScript: Qt.resolvedUrl("hotkeys.py").toString().replace(/^file:\/\//, "")

    // Settings
    readonly property int durationSec: RH.clampDuration(plugin ? plugin.setting("duration", "30") : "30")
    readonly property string storageMode: {
        var s = plugin ? String(plugin.setting("storage", "ram") || "ram") : "ram";
        return s === "disk" ? "disk" : "ram";
    }
    readonly property int fpsPref: {
        var f = parseInt(plugin ? plugin.setting("fps", "60") : "60", 10);
        return (f === 30 || f === 60 || f === 120) ? f : 60;
    }
    readonly property string qualityPref: {
        var q = plugin ? String(plugin.setting("quality", "very_high") || "very_high") : "very_high";
        return ["medium", "high", "very_high", "ultra"].indexOf(q) >= 0 ? q : "very_high";
    }
    readonly property string saveDirRaw: plugin ? String(plugin.setting("saveDir", "~/Videos/Replays") || "~/Videos/Replays").trim() : "~/Videos/Replays"
    readonly property bool recordDesktopAudio: plugin ? (plugin.setting("recordDesktopAudio", true) !== false) : true
    readonly property bool recordMic: plugin ? (plugin.setting("recordMic", false) === true) : false
    readonly property bool autostartEnabled: plugin ? (plugin.setting("autostart", false) === true) : false
    readonly property bool notifyOnSave: plugin ? (plugin.setting("notifyOnSave", true) !== false) : true
    readonly property string clipBindsRaw: plugin ? String(plugin.setting("clipBindsJson", "[]") || "[]") : "[]"
    readonly property var clipBinds: RH.parseBindsJson(clipBindsRaw)

    // Buffer must be at least as long as the longest custom clip bind
    readonly property int effectiveBufferSec: Math.max(durationSec, RH.maxBindDuration(clipBinds))

    // Live replay state
    property bool isRunning: false
    property bool isStarting: false
    property bool isSaving: false
    property bool justSaved: false
    property string activeMonitor: ""
    property int activeFps: 60
    property string activeQuality: "very_high"
    property int activeDuration: 30
    property string activeStorage: "ram"
    property string lastSavedPath: ""
    property int lastSavedDuration: 30
    property string lastError: ""
    property var recentClips: []

    // Multi-WM hotkey state
    property string hotkeyWm: "unknown"
    property bool hotkeySupported: false
    property string hotkeyConfigPath: ""
    property bool hotkeyBusy: false
    property string hotkeyStatus: ""
    property bool hotkeyError: false

    property bool _gone: false
    property bool _restartAfterStop: false
    property var _pendingOverrides: null
    property int _pendingSaveTargetSec: 0
    property var _pendingBindsToSave: null

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string pidFile: runtimeDir + "/serpantinum-instant-replay.pid"
    readonly property string ipcSaveCommand: "serpantinum ipc call plugins call eclipsefatima.instant-replay saveClip 30"

    function tr(key, fb) {
        return (plugin && plugin.t) ? plugin.t(key, fb) : fb;
    }

    function shortDurationLabel(sec) {
        return RH.formatDurationShort(
            sec !== undefined ? sec : durationSec,
            tr("unit_s", "s"),
            tr("unit_m", "m")
        );
    }

    // --- Public Replay control ---
    function start(overrides) {
        if (_gone) return "error: unloading";
        if (!canExec) {
            lastError = tr("err_no_exec", "Exec permission is required");
            return "error: no exec permission";
        }
        if (isRunning || isStarting) {
            if (overrides) {
                _pendingOverrides = overrides;
                _restartAfterStop = true;
                stop();
                return "restarting";
            }
            return "already_running";
        }

        lastError = "";
        isStarting = true;

        var ov = overrides || ({});
        var mon = (ov.monitor && String(ov.monitor).trim() !== "")
            ? String(ov.monitor).trim()
            : ((Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0].name) ? Quickshell.screens[0].name : "screen");

        var fps = (ov.fps && Number(ov.fps) > 0) ? Math.round(Number(ov.fps)) : fpsPref;
        var qual = (ov.quality && String(ov.quality) !== "") ? String(ov.quality) : qualityPref;
        var deskOn = (ov.deskAudio !== undefined) ? !!ov.deskAudio : recordDesktopAudio;
        var micOn = (ov.micAudio !== undefined) ? !!ov.micAudio : recordMic;
        var dur = RH.clampDuration(ov.duration !== undefined ? ov.duration : effectiveBufferSec);
        var stor = storageMode;
        var outDir = saveDirRaw !== "" ? saveDirRaw : "~/Videos/Replays";

        activeMonitor = mon;
        activeFps = fps;
        activeQuality = qual;
        activeDuration = dur;
        activeStorage = stor;

        var script = [
            'set -e',
            'OUT_DIR="$1"; PID_FILE="$2"; MON="$3"; FPS="$4"; QUAL="$5"; DUR="$6"; STOR="$7"; DESK="$8"; MIC="$9"',
            'case "$OUT_DIR" in "~"|"~"/*) OUT_DIR="$HOME${OUT_DIR#\\~}" ;; esac',
            'mkdir -p "$OUT_DIR"',
            'if [ -f "$PID_FILE" ]; then OLD=$(cat "$PID_FILE" 2>/dev/null || true); if [ -n "$OLD" ] && kill -0 "$OLD" 2>/dev/null; then kill -INT "$OLD" 2>/dev/null || true; sleep 0.25; fi; fi',
            'echo $$ > "$PID_FILE"',
            'AUDIO_ARG=""',
            'DESK_DEV=""',
            'if [ "$DESK" = "1" ]; then',
            '  SINK=$(pactl get-default-sink 2>/dev/null || true)',
            '  if [ -n "$SINK" ]; then DESK_DEV="${SINK}.monitor"; else DESK_DEV="default_output"; fi',
            'fi',
            'MIC_SRC=""',
            'if [ "$MIC" = "1" ]; then',
            '  MIC_SRC=$(pactl get-default-source 2>/dev/null || true)',
            '  if [ -z "$MIC_SRC" ]; then MIC_SRC="default_input"; fi',
            'fi',
            'if [ -n "$DESK_DEV" ] && [ -n "$MIC_SRC" ]; then AUDIO_ARG="${DESK_DEV}|${MIC_SRC}"; elif [ -n "$DESK_DEV" ]; then AUDIO_ARG="$DESK_DEV"; elif [ -n "$MIC_SRC" ]; then AUDIO_ARG="$MIC_SRC"; fi',
            'set -- -w "$MON" -c mp4 -f "$FPS" -q "$QUAL" -r "$DUR" -replay-storage "$STOR" -ac aac -fallback-cpu-encoding yes',
            'if [ -n "$AUDIO_ARG" ]; then set -- "$@" -a "$AUDIO_ARG"; fi',
            'exec gpu-screen-recorder "$@" -o "$OUT_DIR"'
        ].join("\n");

        gsrProc.command = [
            "sh", "-c", script, "_",
            outDir, pidFile, mon, String(fps), qual, String(dur), stor,
            deskOn ? "1" : "0", micOn ? "1" : "0"
        ];
        gsrProc.running = true;
        startConfirmTimer.restart();
        return "starting";
    }

    function stop() {
        startConfirmTimer.stop();
        if (!canExec) return "error: no exec";
        stopProc.command = [
            "sh", "-c",
            'PF="$1"; if [ -f "$PF" ]; then P=$(cat "$PF" 2>/dev/null || true); if [ -n "$P" ] && kill -0 "$P" 2>/dev/null; then kill -INT "$P" 2>/dev/null || true; fi; rm -f "$PF"; fi',
            "_", pidFile
        ];
        stopProc.running = true;
        if (!gsrProc.running) {
            isRunning = false;
            isStarting = false;
        }
        return "stopping";
    }

    function toggle(overrides) {
        if (isRunning || isStarting) return stop();
        return start(overrides);
    }

    function quickTrigger(overrides) {
        if (isRunning) return saveClip(durationSec);
        if (isStarting) return "starting";
        return start(overrides);
    }

    function save() {
        return saveClip(durationSec);
    }

    function saveClip(targetSec) {
        if (_gone || !canExec) return "error: unavailable";
        if (!isRunning) return "not_running";
        var want = (targetSec !== undefined && targetSec !== null && String(targetSec).trim() !== "")
            ? RH.clampDuration(targetSec)
            : durationSec;
        _pendingSaveTargetSec = want;
        isSaving = true;
        saveResetTimer.restart();
        saveProc.command = [
            "sh", "-c",
            'PF="$1"; if [ -f "$PF" ]; then P=$(cat "$PF" 2>/dev/null || true); if [ -n "$P" ] && kill -0 "$P" 2>/dev/null; then kill -USR1 "$P" 2>/dev/null && exit 0; fi; fi; exit 1',
            "_", pidFile
        ];
        saveProc.running = true;
        return "saving:" + want;
    }

    function setDuration(sec) {
        var clamped = RH.clampDuration(sec);
        if (plugin) plugin.setSetting("duration", String(clamped));
        var needed = Math.max(clamped, RH.maxBindDuration(clipBinds));
        if (isRunning && needed !== activeDuration) {
            _pendingOverrides = { duration: needed };
            _restartAfterStop = true;
            stop();
        }
        return clamped;
    }

    function cycleDuration(step) {
        var next = (step && step < 0) ? RH.prevDuration(durationSec) : RH.nextDuration(durationSec);
        return setDuration(next);
    }

    // --- Multi-WM Clip Binds management ---
    function refreshHotkeyInfo() {
        if (!canExec || _gone) return;
        hkInfoProc.command = ["python3", hotkeysScript, "info"];
        hkInfoProc.running = true;
    }

    function _syncBinds(nextList) {
        if (!canExec || _gone) {
            hotkeyError = true;
            hotkeyStatus = tr("err_no_exec", "Exec permission is required");
            return false;
        }
        hotkeyBusy = true;
        hotkeyError = false;
        hotkeyStatus = "";
        _pendingBindsToSave = nextList;
        hkSyncProc.command = ["python3", hotkeysScript, "sync", JSON.stringify(nextList)];
        hkSyncProc.running = true;
        return true;
    }

    function addBind(combo, duration) {
        var c = String(combo || "").trim();
        if (c === "") return false;
        var dur = RH.clampDuration(duration);
        var list = clipBinds.slice();
        var low = c.toLowerCase();
        var replaced = false;
        for (var i = 0; i < list.length; i++) {
            if (String(list[i].combo || "").toLowerCase() === low) {
                list[i] = { combo: c, duration: dur };
                replaced = true;
                break;
            }
        }
        if (!replaced) list.push({ combo: c, duration: dur });
        return _syncBinds(list);
    }

    function removeBind(combo) {
        var low = String(combo || "").trim().toLowerCase();
        var list = [];
        for (var i = 0; i < clipBinds.length; i++) {
            if (String(clipBinds[i].combo || "").toLowerCase() !== low) {
                list.push(clipBinds[i]);
            }
        }
        return _syncBinds(list);
    }

    function openClip(path) {
        if (!canExec || !path) return;
        Quickshell.execDetached(["xdg-open", String(path)]);
    }

    function openFolder() {
        if (!canExec) return;
        var outDir = saveDirRaw !== "" ? saveDirRaw : "~/Videos/Replays";
        Quickshell.execDetached([
            "sh", "-c",
            'D="$1"; case "$D" in "~"|"~"/*) D="$HOME${D#\\~}" ;; esac; mkdir -p "$D"; exec xdg-open "$D"',
            "_", outDir
        ]);
    }

    function deleteClip(path) {
        if (!canExec || !path) return;
        deleteProc.command = ["rm", "-f", String(path)];
        deleteProc.running = true;
    }

    function refreshClips() {
        if (!canExec || _gone) return;
        var outDir = saveDirRaw !== "" ? saveDirRaw : "~/Videos/Replays";
        listProc.command = [
            "sh", "-c",
            'D="$1"; case "$D" in "~"|"~"/*) D="$HOME${D#\\~}" ;; esac; [ -d "$D" ] || exit 0; find "$D" -maxdepth 1 -type f \\( -name "*.mp4" -o -name "*.mkv" \\) -printf "%T@|%s|%p\\n" 2>/dev/null | sort -t"|" -k1,1nr | head -n 12',
            "_", outDir
        ];
        listProc.running = true;
    }

    function status() {
        return {
            canExec: canExec,
            isRunning: isRunning,
            isStarting: isStarting,
            isSaving: isSaving,
            durationSec: durationSec,
            effectiveBufferSec: effectiveBufferSec,
            activeDuration: activeDuration,
            activeMonitor: activeMonitor,
            activeFps: activeFps,
            activeQuality: activeQuality,
            activeStorage: activeStorage,
            lastSavedPath: lastSavedPath,
            lastSavedDuration: lastSavedDuration,
            lastError: lastError,
            recentCount: recentClips.length,
            bindsCount: clipBinds.length,
            hotkeyWm: hotkeyWm,
            hotkeySupported: hotkeySupported
        };
    }

    // --- Rolling buffer process ---
    Process {
        id: gsrProc
        stdout: SplitParser {
            onRead: function(line) {
                var txt = String(line || "").trim();
                if (txt.endsWith(".mp4") || txt.endsWith(".mkv")) {
                    root._onRawClipWritten(txt);
                }
            }
        }
        stderr: SplitParser {
            onRead: function(line) {
                var txt = String(line || "").trim();
                if (txt.indexOf("error") >= 0 || txt.indexOf("Error") >= 0 || txt.indexOf("failed") >= 0) {
                    root.lastError = txt;
                }
            }
        }
        onExited: function(code) {
            startConfirmTimer.stop();
            root.isRunning = false;
            root.isStarting = false;
            root.isSaving = false;
            if (root._restartAfterStop && !root._gone) {
                root._restartAfterStop = false;
                var ov = root._pendingOverrides;
                root._pendingOverrides = null;
                restartDelayTimer.pendingOverrides = ov;
                restartDelayTimer.restart();
            } else if (code !== 0 && !root._gone && root.lastError !== "" && root.plugin) {
                root.plugin.notify(
                    root.tr("name", "Instant replay"),
                    root.lastError,
                    { icon: "dialog-warning" }
                );
            }
        }
    }

    Timer {
        id: startConfirmTimer
        interval: 650
        repeat: false
        onTriggered: {
            if (gsrProc.running && !root._gone) {
                root.isStarting = false;
                root.isRunning = true;
                if (root.plugin) {
                    var msg = root.tr("osd_started", "Replay armed") + " (" + root.shortDurationLabel(root.activeDuration) + ")";
                    root.plugin.osd.show({
                        icon: "󰑙",
                        label: msg,
                        color: ThemeBackend.blue
                    });
                }
            }
        }
    }

    Timer {
        id: restartDelayTimer
        interval: 280
        repeat: false
        property var pendingOverrides: null
        onTriggered: {
            if (!root._gone) root.start(pendingOverrides);
            pendingOverrides = null;
        }
    }

    Timer {
        id: saveResetTimer
        interval: 5000
        repeat: false
        onTriggered: root.isSaving = false
    }

    Timer {
        id: justSavedTimer
        interval: 2600
        repeat: false
        onTriggered: root.justSaved = false
    }

    function _onRawClipWritten(path) {
        var target = _pendingSaveTargetSec > 0 ? _pendingSaveTargetSec : activeDuration;
        _pendingSaveTargetSec = 0;

        // If the requested bind duration is shorter than the active rolling buffer,
        // losslessly stream-copy only the last `target` seconds via ffmpeg (~0.1s).
        if (target > 0 && target < activeDuration) {
            trimProc.targetPath = path;
            trimProc.targetDuration = target;
            trimProc.command = [
                "sh", "-c",
                'IN="$1"; SEC="$2"; if command -v ffmpeg >/dev/null 2>&1; then TMP="${IN%.mp4}.trim.mp4"; if ffmpeg -y -loglevel error -sseof "-$SEC" -i "$IN" -c copy -movflags +faststart "$TMP" && [ -s "$TMP" ]; then mv -f "$TMP" "$IN"; else rm -f "$TMP"; fi; fi',
                "_", path, String(target)
            ];
            trimProc.running = true;
            return;
        }
        _finalizeSavedClip(path, activeDuration);
    }

    function _finalizeSavedClip(path, durSec) {
        isSaving = false;
        saveResetTimer.stop();
        lastSavedPath = path;
        lastSavedDuration = durSec;
        justSaved = true;
        justSavedTimer.restart();
        refreshClips();

        var fname = RH.baseName(path);
        var durLbl = shortDurationLabel(durSec);
        if (plugin) {
            plugin.osd.show({
                icon: "󰄬",
                label: tr("osd_saved", "Replay saved") + " (" + durLbl + ")",
                color: ThemeBackend.green
            });
            if (notifyOnSave) {
                plugin.notify(
                    tr("notify_saved_title", "Replay saved") + " (" + durLbl + ")",
                    fname,
                    { icon: "video-x-generic" }
                );
            }
        }
    }

    Process {
        id: trimProc
        property string targetPath: ""
        property int targetDuration: 30
        onExited: root._finalizeSavedClip(targetPath, targetDuration)
    }

    Process { id: stopProc }
    Process {
        id: saveProc
        onExited: function(code) {
            if (code !== 0) {
                root.isSaving = false;
                root.isRunning = false;
            }
        }
    }
    Process {
        id: deleteProc
        onExited: root.refreshClips()
    }
    Process {
        id: listProc
        stdout: StdioCollector {
            id: listOut
            onStreamFinished: {
                var lines = String(listOut.text || "").split("\n");
                var arr = [];
                for (var i = 0; i < lines.length; i++) {
                    var ln = lines[i].trim();
                    if (!ln) continue;
                    var parts = ln.split("|");
                    if (parts.length < 3) continue;
                    var epoch = parseFloat(parts[0]) || 0;
                    var sz = parseInt(parts[1], 10) || 0;
                    var p = parts.slice(2).join("|");
                    arr.push({
                        path: p,
                        name: RH.baseName(p),
                        sizeText: RH.formatBytes(sz),
                        timeText: RH.formatClipTime(epoch)
                    });
                }
                root.recentClips = arr;
            }
        }
    }

    Process {
        id: hkInfoProc
        stdout: StdioCollector {
            id: hkInfoOut
            onStreamFinished: {
                try {
                    var info = JSON.parse(String(hkInfoOut.text || "{}"));
                    root.hotkeyWm = String(info.wm || "unknown");
                    root.hotkeySupported = !!info.supported;
                    root.hotkeyConfigPath = String(info.configPath || "");
                } catch (e) {
                    root.hotkeyWm = "unknown";
                    root.hotkeySupported = false;
                }
            }
        }
    }

    Process {
        id: hkSyncProc
        stdout: StdioCollector {
            id: hkSyncOut
            onStreamFinished: {
                root.hotkeyBusy = false;
                try {
                    var res = JSON.parse(String(hkSyncOut.text || "{}"));
                    if (res.ok) {
                        var saved = Array.isArray(res.binds) ? res.binds : (root._pendingBindsToSave || []);
                        if (root.plugin) root.plugin.setSetting("clipBindsJson", JSON.stringify(saved));
                        root.hotkeyError = false;
                        root.hotkeyStatus = res.reloaded
                            ? root.tr("bind_saved_reloaded", "Saved & reloaded")
                            : root.tr("bind_saved", "Saved to WM config");
                        var needed = Math.max(root.durationSec, RH.maxBindDuration(saved));
                        if (root.isRunning && needed > root.activeDuration) {
                            root._pendingOverrides = { duration: needed };
                            root._restartAfterStop = true;
                            root.stop();
                        }
                    } else {
                        root.hotkeyError = true;
                        root.hotkeyStatus = String(res.error || root.tr("bind_failed", "Failed to save bind"));
                    }
                } catch (e) {
                    root.hotkeyError = true;
                    root.hotkeyStatus = root.tr("bind_failed", "Failed to save bind");
                }
                root._pendingBindsToSave = null;
            }
        }
    }

    Ipc {
        function start(): string {
            return String(root.start());
        }
        function stop(): string {
            return String(root.stop());
        }
        function toggle(): string {
            return String(root.toggle());
        }
        function save(): string {
            return String(root.save());
        }
        function saveClip(sec): string {
            return String(root.saveClip(sec));
        }
        function quickTrigger(): string {
            return String(root.quickTrigger());
        }
        function setDuration(sec): string {
            return String(root.setDuration(sec));
        }
        function addBind(combo, sec): string {
            var c = String(combo || "").trim();
            var d = sec;
            if ((d === undefined || d === null || String(d) === "") && c.indexOf(":") > 0) {
                var idx = c.lastIndexOf(":");
                d = c.slice(idx + 1);
                c = c.slice(0, idx);
            }
            return root.addBind(c, d) ? "syncing" : "error";
        }
        function removeBind(combo): string {
            return root.removeBind(combo) ? "syncing" : "error";
        }
        function status(): string {
            return JSON.stringify(root.status());
        }
    }

    onLoaded: {
        refreshClips();
        refreshHotkeyInfo();
        if (autostartEnabled) {
            Qt.callLater(function() {
                if (!root._gone && root.autostartEnabled) root.start();
            });
        }
    }

    onUnloading: leave()
    Component.onDestruction: leave()

    function leave() {
        if (_gone) return;
        _gone = true;
        _restartAfterStop = false;
        if (isRunning || isStarting || gsrProc.running) {
            stop();
        }
    }
}
