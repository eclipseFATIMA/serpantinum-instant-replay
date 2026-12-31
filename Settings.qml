import QtQuick
import QtQuick.Layouts
import qs.sdk
import qs.reusables
import "ReplayHelpers.js" as RH

SettingsPage {
    id: root

    readonly property var main: plugin ? plugin.main : null
    readonly property var th: plugin ? plugin.theme : null

    property bool recording: false
    property int draftDuration: 30

    spacing: plugin ? plugin.s(6) : 6

    function ps(v) {
        return plugin ? Math.round(plugin.s(v)) : Math.round(v);
    }

    function tr(key, fb) {
        return (plugin && plugin.t) ? plugin.t(key, fb) : fb;
    }

    readonly property var monitorValues: {
        var vals = ["auto", "screen"];
        var list = (main && main.availableMonitors) ? main.availableMonitors : [];
        for (var i = 0; i < list.length; i++) {
            if (vals.indexOf(list[i]) < 0) vals.push(list[i]);
        }
        return vals;
    }

    readonly property var monitorOptions: {
        var opts = [
            root.tr("mon_auto", "Auto (focused screen)"),
            root.tr("mon_all", "All screens")
        ];
        var list = (main && main.availableMonitors) ? main.availableMonitors : [];
        for (var i = 0; i < list.length; i++) {
            opts.push(list[i]);
        }
        return opts;
    }

    Component.onCompleted: {
        if (main) {
            main.refreshHotkeyInfo();
            draftDuration = main.durationSec;
            setDurPicker.value = draftDuration;
        }
    }

    function _handleKey(ev) {
        if (!root.recording) return;
        ev.accepted = true;
        if (ev.key === Qt.Key_Escape && ev.modifiers === Qt.NoModifier) {
            root.recording = false;
            return;
        }
        var keyName = RH.qtKeyToName(ev.key, ev.text, Qt);
        if (keyName === "") return;

        var mods = [];
        if (ev.modifiers & Qt.MetaModifier) mods.push("Super");
        if (ev.modifiers & Qt.ControlModifier) mods.push("Ctrl");
        if (ev.modifiers & Qt.AltModifier) mods.push("Alt");
        if (ev.modifiers & Qt.ShiftModifier) mods.push("Shift");

        if (mods.length === 0 && !RH.isSafeBareKey(keyName)) {
            if (main) {
                main.setHotkeyValidationError(
                    root.tr("bind_needs_modifier", "Add a modifier (Alt, Ctrl, Super, Shift) or use F1–F12.")
                );
            }
            root.recording = false;
            return;
        }

        var combo = mods.length > 0 ? (mods.join("+") + "+" + keyName) : keyName;
        root.recording = false;
        if (main) {
            var sec = RH.clampDuration(Math.round(setDurPicker.value));
            root.draftDuration = sec;
            main.addBind(combo, sec);
        }
    }

    Item {
        id: keyCatcher
        width: 0
        height: 0
        focus: root.recording
        Keys.onPressed: function(ev) { root._handleKey(ev); }
        onActiveFocusChanged: {
            if (!activeFocus && root.recording) root.recording = false;
        }
    }

    // --- 1. Interactive 1-Step Clip Hotkey Binds ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("popup_binds", "Clip hotkeys")
        description: {
            if (!main || !main.canExec) return root.tr("err_no_exec", "Exec permission is required");
            if (root.recording) return root.tr("bind_recording_hint", "Press any key or combination (e.g. Alt+F10, F9). Press Esc to cancel.");
            var wm = RH.wmLabel(main.hotkeyWm);
            if (main.hotkeyStatus !== "") return wm !== "" ? (wm + " · " + main.hotkeyStatus) : main.hotkeyStatus;
            if (!main.hotkeySupported) return root.tr("bind_manual_hint", "Bind manually in your WM config:") + " " + main.ipcSaveCommand;
            var base = root.tr("bind_desc", "Add one or more shortcuts to save the last N seconds instantly.");
            return wm !== "" ? (wm + " · " + base) : base;
        }

        RowLayout {
            spacing: root.ps(6)
            visible: !!(main && main.hotkeySupported)

            PluginNumber {
                id: setDurPicker
                plugin: root.plugin
                implicitWidth: root.ps(120)
                implicitHeight: root.ps(32)
                from: 5
                to: 300
                stepSize: 5
                decimals: 0
                suffix: root.tr("unit_s", "s")
                value: root.draftDuration
                accentColor: root.th ? root.th.blue : "#89b4fa"
                onTriggered: root.draftDuration = RH.clampDuration(Math.round(value))
            }

            PluginButton {
                enabled: !!(main && main.canExec && !main.hotkeyBusy)
                icon: root.recording ? "󰌌" : "󰐕"
                text: root.recording
                    ? root.tr("bind_press", "Press keys…")
                    : root.tr("bind_add_btn", "Add hotkey")
                accentColor: root.recording ? (root.th ? root.th.mauve : "#cba6f7") : (root.th ? root.th.blue : "#89b4fa")
                textColor: root.th ? root.th.crust : "#11111b"
                onClicked: {
                    root.recording = !root.recording;
                    if (root.recording) keyCatcher.forceActiveFocus();
                }
            }
        }
    }

    // Active binds list in Settings
    Repeater {
        model: main ? main.clipBinds : []

        SettingsRow {
            required property var modelData
            Layout.fillWidth: true
            searchable: false
            bottomSpacing: 0
            title: RH.formatCombo(modelData.combo)
            description: root.tr("bind_row_desc", "Saves the last") + " " + (main ? main.shortDurationLabel(modelData.duration) : (modelData.duration + "s"))

            PluginIconButton {
                icon: "󰆴"
                size: root.ps(32)
                iconFontSize: root.ps(14)
                accentColor: root.th ? root.th.surface1 : "#45475a"
                textColor: root.th ? root.th.red : "#f38ba8"
                enabled: !(main && main.hotkeyBusy)
                onClicked: if (main) main.removeBind(modelData.combo)
            }
        }
    }

    // --- 2. Monitor selection ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_monitor", "Capture screen")
        description: root.tr("set_monitor_desc", "Which monitor to record in the rolling replay buffer.")

        PluginDropdown {
            plugin: root.plugin
            implicitWidth: root.ps(190)
            settingKey: "monitor"
            defaultValue: "auto"
            values: root.monitorValues
            options: root.monitorOptions
        }
    }

    // --- 3. Default replay duration ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_duration", "Replay duration")
        description: root.tr("set_duration_desc", "Default number of recent seconds kept in the rolling buffer.")

        PluginDropdown {
            plugin: root.plugin
            implicitWidth: root.ps(180)
            settingKey: "duration"
            defaultValue: "30"
            values: ["15", "30", "45", "60", "90", "120", "180", "300"]
            options: [
                root.tr("dur_15", "15 seconds"),
                root.tr("dur_30", "30 seconds"),
                root.tr("dur_45", "45 seconds"),
                root.tr("dur_60", "1 minute"),
                root.tr("dur_90", "1.5 minutes"),
                root.tr("dur_120", "2 minutes"),
                root.tr("dur_180", "3 minutes"),
                root.tr("dur_300", "5 minutes")
            ]
        }
    }

    // --- 4. Buffer storage ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_storage", "Buffer storage")
        description: root.tr("set_storage_desc", "Keep the rolling buffer in RAM (zero SSD wear) or on disk.")

        PluginDropdown {
            plugin: root.plugin
            implicitWidth: root.ps(180)
            settingKey: "storage"
            defaultValue: "ram"
            values: ["ram", "disk"]
            options: [
                root.tr("stor_ram", "RAM (recommended)"),
                root.tr("stor_disk", "Disk")
            ]
        }
    }

    // --- 5. Frame rate ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_fps", "Frame rate")
        description: root.tr("set_fps_desc", "Capture FPS for the rolling replay buffer.")

        PluginDropdown {
            plugin: root.plugin
            implicitWidth: root.ps(140)
            settingKey: "fps"
            defaultValue: "60"
            values: ["30", "60", "120"]
            options: ["30 FPS", "60 FPS", "120 FPS"]
        }
    }

    // --- 6. Quality ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_quality", "Video quality")
        description: root.tr("set_quality_desc", "Encoder quality preset for saved replay clips.")

        PluginDropdown {
            plugin: root.plugin
            implicitWidth: root.ps(180)
            settingKey: "quality"
            defaultValue: "very_high"
            values: ["medium", "high", "very_high", "ultra"]
            options: [
                root.tr("qual_medium", "Medium"),
                root.tr("qual_high", "High"),
                root.tr("qual_very_high", "Very high"),
                root.tr("qual_ultra", "Ultra")
            ]
        }
    }

    // --- 7. Output folder ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_savedir", "Output folder")
        description: root.tr("set_savedir_desc", "Directory where saved replay MP4 files are written.")

        PluginInput {
            plugin: root.plugin
            settingKey: "saveDir"
            defaultValue: "~/Videos/Replays"
        }
    }

    // --- 8. Desktop audio ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_desk_audio", "Record desktop audio")
        description: root.tr("set_desk_audio_desc", "Capture default output audio in replay clips.")

        PluginSwitch {
            plugin: root.plugin
            settingKey: "recordDesktopAudio"
            defaultValue: true
            accentColor: root.th ? root.th.blue : "#89b4fa"
        }
    }

    // --- 9. Microphone ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_mic", "Record microphone")
        description: root.tr("set_mic_desc", "Also capture default microphone audio in replay clips.")

        PluginSwitch {
            plugin: root.plugin
            settingKey: "recordMic"
            defaultValue: false
            accentColor: root.th ? root.th.blue : "#89b4fa"
        }
    }

    // --- 10. Autostart ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_autostart", "Arm automatically on login")
        description: root.tr("set_autostart_desc", "Start the rolling replay buffer automatically when Serpantinum loads.")

        PluginSwitch {
            plugin: root.plugin
            settingKey: "autostart"
            defaultValue: false
            accentColor: root.th ? root.th.blue : "#89b4fa"
        }
    }

    // --- 11. Notify on save ---
    SettingsRow {
        Layout.fillWidth: true
        searchable: false
        wrapText: true
        bottomSpacing: 0
        title: root.tr("set_notify", "Desktop notification on save")
        description: root.tr("set_notify_desc", "Show a notification with the clip filename after saving a replay.")

        PluginSwitch {
            plugin: root.plugin
            settingKey: "notifyOnSave"
            defaultValue: true
            accentColor: root.th ? root.th.blue : "#89b4fa"
        }
    }
}
