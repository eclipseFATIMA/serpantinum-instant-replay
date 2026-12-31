import QtQuick
import QtQuick.Layouts
import qs.sdk
import "ReplayHelpers.js" as RH

Popup {
    id: popup

    readonly property var main: plugin ? plugin.main : null
    readonly property var th: plugin ? plugin.theme : null
    readonly property real radiusVal: th ? th.borderRadius : 12
    readonly property bool armed: !!(main && (main.isRunning || main.isStarting))
    readonly property bool savedFlash: !!(main && main.justSaved)

    property bool recordingBind: false
    property int draftDuration: 30
    property string pendingDeletePath: ""

    function ps(v) {
        return plugin ? Math.round(plugin.s(v)) : Math.round(v);
    }

    function tr(key, fb) {
        return (plugin && plugin.t) ? plugin.t(key, fb) : fb;
    }

    Timer {
        id: deleteConfirmTimer
        interval: 3000
        repeat: false
        onTriggered: popup.pendingDeletePath = ""
    }

    onShownChanged: {
        if (shown && main) {
            main.refreshClips();
            main.refreshHotkeyInfo();
            draftDuration = main.durationSec;
            durPicker.value = draftDuration;
        } else {
            recordingBind = false;
            pendingDeletePath = "";
            deleteConfirmTimer.stop();
        }
    }

    Component.onCompleted: {
        if (main) {
            main.refreshClips();
            main.refreshHotkeyInfo();
            draftDuration = main.durationSec;
            durPicker.value = draftDuration;
        }
    }

    function _handleKey(ev) {
        if (!popup.recordingBind) return;
        ev.accepted = true;
        if (ev.key === Qt.Key_Escape && ev.modifiers === Qt.NoModifier) {
            popup.recordingBind = false;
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
            if (popup.main) {
                popup.main.setHotkeyValidationError(
                    popup.tr("bind_needs_modifier", "Add a modifier (Alt, Ctrl, Super, Shift) or use F1–F12.")
                );
            }
            popup.recordingBind = false;
            return;
        }

        var combo = mods.length > 0 ? (mods.join("+") + "+" + keyName) : keyName;
        popup.recordingBind = false;
        if (popup.main) {
            var sec = RH.clampDuration(Math.round(durPicker.value));
            popup.draftDuration = sec;
            popup.main.addBind(combo, sec);
        }
    }

    Item {
        id: keyCatcher
        width: 0
        height: 0
        focus: popup.recordingBind
        Keys.onPressed: function(ev) { popup._handleKey(ev); }
        onActiveFocusChanged: {
            if (!activeFocus && popup.recordingBind) popup.recordingBind = false;
        }
    }

    PluginCard {
        anchors.fill: parent
        baseColor: popup.th ? popup.th.base : "#1e1e2e"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: popup.ps(14)
            spacing: popup.ps(10)

            // Header + Armed switch pinned to right edge
            RowLayout {
                Layout.fillWidth: true
                spacing: popup.ps(8)

                PluginIcon {
                    text: "󰑙"
                    font.pixelSize: popup.ps(18)
                    color: popup.armed ? (popup.th ? popup.th.blue : "#89b4fa") : (popup.th ? popup.th.subtext0 : "#a6adc8")
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    PluginText {
                        Layout.fillWidth: true
                        text: popup.tr("name", "Instant replay")
                        textFormat: Text.PlainText
                        font.pixelSize: popup.ps(14)
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    PluginText {
                        Layout.fillWidth: true
                        text: popup.armed
                            ? (popup.tr("status_armed", "Buffering") + " • " + (popup.main ? popup.main.shortDurationLabel(popup.main.activeDuration) : "30s") + " • " + (popup.main && popup.main.activeStorage === "ram" ? "RAM" : "Disk"))
                            : popup.tr("status_off", "Standby")
                        textFormat: Text.PlainText
                        font.pixelSize: popup.ps(11)
                        color: popup.armed ? (popup.th ? popup.th.green : "#a6e3a1") : (popup.th ? popup.th.subtext0 : "#a6adc8")
                        elide: Text.ElideRight
                    }
                }

                PluginSwitch {
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    checked: popup.armed
                    accentColor: popup.th ? popup.th.blue : "#89b4fa"
                    onToggled: function(val) {
                        if (!popup.main) return;
                        if (val) popup.main.start();
                        else popup.main.stop();
                    }
                }
            }

            // Primary Save Replay button (dims clearly in Standby)
            PluginButton {
                Layout.fillWidth: true
                implicitHeight: popup.ps(36)
                enabled: popup.armed && !(popup.main && popup.main.isSaving)
                opacity: enabled ? 1.0 : 0.55
                icon: popup.savedFlash ? "󰄬" : "󰆓"
                text: popup.savedFlash
                    ? popup.tr("btn_saved", "Replay saved")
                    : (popup.tr("btn_save_last", "Save last") + " " + (popup.main ? popup.main.shortDurationLabel(popup.main.durationSec) : "30s"))
                accentColor: {
                    if (popup.savedFlash) return popup.th ? popup.th.green : "#a6e3a1";
                    if (!popup.armed) return popup.th ? popup.th.surface1 : "#45475a";
                    return popup.th ? popup.th.blue : "#89b4fa";
                }
                textColor: (popup.armed || popup.savedFlash)
                    ? (popup.th ? popup.th.crust : "#11111b")
                    : (popup.th ? popup.th.subtext0 : "#a6adc8")
                onClicked: if (popup.main) popup.main.save()
            }

            // Equal-width default buffer length chips
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: durCol.implicitHeight + popup.ps(14)
                radius: popup.radiusVal
                color: popup.th ? popup.th.surface0 : "#313244"

                ColumnLayout {
                    id: durCol
                    anchors.fill: parent
                    anchors.margins: popup.ps(8)
                    spacing: popup.ps(6)

                    PluginText {
                        Layout.fillWidth: true
                        text: popup.tr("popup_duration", "Default clip length")
                        textFormat: Text.PlainText
                        font.pixelSize: popup.ps(11)
                        font.bold: true
                        color: popup.th ? popup.th.subtext0 : "#a6adc8"
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: popup.ps(5)

                        Repeater {
                            model: RH.QUICK_DURATIONS

                            PluginButton {
                                required property int modelData
                                readonly property bool chosen: popup.main && popup.main.durationSec === modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: popup.ps(26)
                                horizontalPadding: popup.ps(4)
                                textFontSize: popup.ps(11)
                                text: popup.main ? popup.main.shortDurationLabel(modelData) : (modelData + "s")
                                accentColor: chosen ? (popup.th ? popup.th.blue : "#89b4fa") : (popup.th ? popup.th.surface1 : "#45475a")
                                textColor: chosen ? (popup.th ? popup.th.crust : "#11111b") : (popup.th ? popup.th.text : "#cdd6f4")
                                onClicked: {
                                    if (!popup.main) return;
                                    popup.main.setDuration(modelData);
                                    popup.draftDuration = modelData;
                                    durPicker.value = modelData;
                                }
                            }
                        }
                    }
                }
            }

            // Clip Hotkey Binds section (bounded scrollable list so Recent Replays is never cut off)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: bindsCol.implicitHeight + popup.ps(16)
                radius: popup.radiusVal
                color: popup.th ? popup.th.surface0 : "#313244"

                ColumnLayout {
                    id: bindsCol
                    anchors.fill: parent
                    anchors.margins: popup.ps(8)
                    spacing: popup.ps(6)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: popup.ps(6)

                        PluginIcon {
                            text: "󰌌"
                            font.pixelSize: popup.ps(13)
                            color: popup.th ? popup.th.blue : "#89b4fa"
                        }

                        PluginText {
                            Layout.fillWidth: true
                            text: popup.tr("popup_binds", "Clip hotkeys")
                            textFormat: Text.PlainText
                            font.pixelSize: popup.ps(11)
                            font.bold: true
                            color: popup.th ? popup.th.subtext0 : "#a6adc8"
                        }

                        PluginText {
                            visible: !!(popup.main && RH.wmLabel(popup.main.hotkeyWm) !== "")
                            text: popup.main ? RH.wmLabel(popup.main.hotkeyWm) : ""
                            textFormat: Text.PlainText
                            font.pixelSize: popup.ps(10)
                            color: popup.th ? popup.th.subtext0 : "#a6adc8"
                        }
                    }

                    ListView {
                        id: bindsList
                        Layout.fillWidth: true
                        visible: count > 0
                        Layout.preferredHeight: Math.min(contentHeight, popup.ps(104))
                        spacing: popup.ps(4)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: popup.main ? popup.main.clipBinds : []

                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width
                            height: popup.ps(30)
                            radius: Math.max(4, popup.radiusVal - 2)
                            color: popup.th ? popup.th.surface1 : "#45475a"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: popup.ps(8)
                                anchors.rightMargin: popup.ps(4)
                                spacing: popup.ps(6)

                                PluginText {
                                    Layout.fillWidth: true
                                    text: RH.formatCombo(modelData.combo)
                                    textFormat: Text.PlainText
                                    font.pixelSize: popup.ps(11)
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    implicitWidth: durBadge.implicitWidth + popup.ps(10)
                                    implicitHeight: popup.ps(20)
                                    radius: Math.max(4, popup.radiusVal - 4)
                                    color: Qt.alpha(popup.th ? popup.th.blue : "#89b4fa", 0.22)

                                    PluginText {
                                        id: durBadge
                                        anchors.centerIn: parent
                                        text: popup.main ? popup.main.shortDurationLabel(modelData.duration) : (modelData.duration + "s")
                                        textFormat: Text.PlainText
                                        font.pixelSize: popup.ps(10)
                                        font.bold: true
                                        color: popup.th ? popup.th.blue : "#89b4fa"
                                    }
                                }

                                PluginIconButton {
                                    icon: "󰅖"
                                    size: popup.ps(22)
                                    iconFontSize: popup.ps(12)
                                    accentColor: "transparent"
                                    textColor: popup.th ? popup.th.red : "#f38ba8"
                                    enabled: !(popup.main && popup.main.hotkeyBusy)
                                    onClicked: if (popup.main) popup.main.removeBind(modelData.combo)
                                }
                            }
                        }
                    }

                    // 1-step Add Bind row with native PluginNumber
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: popup.ps(6)
                        visible: !!(popup.main && popup.main.hotkeySupported)

                        PluginNumber {
                            id: durPicker
                            plugin: popup.plugin
                            implicitWidth: popup.ps(116)
                            implicitHeight: popup.ps(32)
                            from: 5
                            to: 300
                            stepSize: 5
                            decimals: 0
                            suffix: popup.tr("unit_s", "s")
                            value: popup.draftDuration
                            accentColor: popup.th ? popup.th.blue : "#89b4fa"
                            onTriggered: popup.draftDuration = RH.clampDuration(Math.round(value))
                        }

                        PluginButton {
                            Layout.fillWidth: true
                            implicitHeight: popup.ps(32)
                            horizontalPadding: popup.ps(10)
                            textFontSize: popup.ps(11)
                            icon: popup.recordingBind ? "󰌌" : "󰐕"
                            text: popup.recordingBind
                                ? popup.tr("bind_press", "Press keys…")
                                : popup.tr("bind_add_btn", "Add hotkey")
                            accentColor: popup.recordingBind
                                ? (popup.th ? popup.th.mauve : "#cba6f7")
                                : (popup.th ? popup.th.surface1 : "#45475a")
                            textColor: popup.recordingBind
                                ? (popup.th ? popup.th.crust : "#11111b")
                                : (popup.th ? popup.th.text : "#cdd6f4")
                            enabled: !(popup.main && popup.main.hotkeyBusy)
                            onClicked: {
                                popup.recordingBind = !popup.recordingBind;
                                if (popup.recordingBind) keyCatcher.forceActiveFocus();
                            }
                        }
                    }

                    PluginText {
                        visible: !!(popup.main && !popup.main.hotkeySupported)
                        Layout.fillWidth: true
                        text: popup.tr("bind_manual_hint", "Bind manually in your WM config:") + " " + (popup.main ? popup.main.ipcSaveCommand : "")
                        textFormat: Text.PlainText
                        font.pixelSize: popup.ps(10)
                        color: popup.th ? popup.th.subtext0 : "#a6adc8"
                        wrapMode: Text.WrapAnywhere
                    }

                    PluginText {
                        visible: !!(popup.main && popup.main.hotkeyStatus !== "")
                        Layout.fillWidth: true
                        text: popup.main ? popup.main.hotkeyStatus : ""
                        textFormat: Text.PlainText
                        font.pixelSize: popup.ps(10)
                        color: (popup.main && popup.main.hotkeyError)
                            ? (popup.th ? popup.th.red : "#f38ba8")
                            : (popup.th ? popup.th.green : "#a6e3a1")
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // Recent replays header
            RowLayout {
                Layout.fillWidth: true
                spacing: popup.ps(6)

                PluginText {
                    Layout.fillWidth: true
                    text: popup.tr("popup_recent", "Recent replays")
                    textFormat: Text.PlainText
                    font.pixelSize: popup.ps(12)
                    font.bold: true
                    color: popup.th ? popup.th.subtext0 : "#a6adc8"
                }

                PluginIconButton {
                    icon: "󰝰"
                    size: popup.ps(26)
                    iconFontSize: popup.ps(14)
                    accentColor: popup.th ? popup.th.surface0 : "#313244"
                    textColor: popup.th ? popup.th.text : "#cdd6f4"
                    onClicked: if (popup.main) popup.main.openFolder()
                }

                PluginIconButton {
                    icon: "󰑐"
                    size: popup.ps(26)
                    iconFontSize: popup.ps(14)
                    accentColor: popup.th ? popup.th.surface0 : "#313244"
                    textColor: popup.th ? popup.th.text : "#cdd6f4"
                    onClicked: if (popup.main) popup.main.refreshClips()
                }
            }

            // Recent clips list (always guaranteed visible space)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: popup.ps(96)
                radius: popup.radiusVal
                color: popup.th ? popup.th.surface0 : "#313244"
                clip: true

                PluginText {
                    anchors.centerIn: parent
                    visible: !popup.main || popup.main.recentClips.length === 0
                    text: popup.tr("popup_empty", "No saved replays yet")
                    textFormat: Text.PlainText
                    font.pixelSize: popup.ps(12)
                    color: popup.th ? popup.th.subtext0 : "#a6adc8"
                }

                ListView {
                    anchors.fill: parent
                    anchors.margins: popup.ps(6)
                    spacing: popup.ps(4)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: popup.main ? popup.main.recentClips : []

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool confirmingDelete: popup.pendingDeletePath === modelData.path
                        width: ListView.view.width
                        height: popup.ps(42)
                        radius: popup.radiusVal
                        color: rowMa.containsMouse ? (popup.th ? popup.th.surface1 : "#45475a") : "transparent"

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (popup.main) popup.main.openClip(modelData.path)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: popup.ps(8)
                            anchors.rightMargin: popup.ps(6)
                            spacing: popup.ps(8)

                            PluginIcon {
                                text: "󰕧"
                                font.pixelSize: popup.ps(16)
                                color: popup.th ? popup.th.blue : "#89b4fa"
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                PluginText {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    textFormat: Text.PlainText
                                    font.pixelSize: popup.ps(11)
                                    font.bold: true
                                    elide: Text.ElideMiddle
                                }

                                PluginText {
                                    Layout.fillWidth: true
                                    text: confirmingDelete
                                        ? popup.tr("clip_confirm_delete", "Click again to move to trash")
                                        : (modelData.timeText + "  •  " + modelData.sizeText)
                                    textFormat: Text.PlainText
                                    font.pixelSize: popup.ps(10)
                                    color: confirmingDelete ? (popup.th ? popup.th.red : "#f38ba8") : (popup.th ? popup.th.subtext0 : "#a6adc8")
                                    elide: Text.ElideRight
                                }
                            }

                            PluginIconButton {
                                icon: "󰐊"
                                size: popup.ps(26)
                                iconFontSize: popup.ps(14)
                                accentColor: popup.th ? popup.th.surface1 : "#45475a"
                                textColor: popup.th ? popup.th.text : "#cdd6f4"
                                onClicked: if (popup.main) popup.main.openClip(modelData.path)
                            }

                            PluginIconButton {
                                icon: confirmingDelete ? "󰄬" : "󰆴"
                                size: popup.ps(26)
                                iconFontSize: popup.ps(13)
                                accentColor: confirmingDelete ? (popup.th ? popup.th.red : "#f38ba8") : (popup.th ? popup.th.surface1 : "#45475a")
                                textColor: confirmingDelete ? (popup.th ? popup.th.crust : "#11111b") : (popup.th ? popup.th.red : "#f38ba8")
                                onClicked: {
                                    if (!popup.main) return;
                                    if (confirmingDelete) {
                                        popup.pendingDeletePath = "";
                                        deleteConfirmTimer.stop();
                                        popup.main.deleteClip(modelData.path);
                                    } else {
                                        popup.pendingDeletePath = modelData.path;
                                        deleteConfirmTimer.restart();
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
