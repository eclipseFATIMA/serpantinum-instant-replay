import QtQuick
import QtQuick.Layouts
import qs
import qs.sdk
import "ReplayHelpers.js" as RH

Popup {
    id: popup

    readonly property var main: plugin ? plugin.main : null
    readonly property bool armed: !!(main && (main.isRunning || main.isStarting))
    readonly property bool savedFlash: !!(main && main.justSaved)

    property bool recordingBind: false
    property int draftDuration: 30

    function tr(key, fb) {
        return (plugin && plugin.t) ? plugin.t(key, fb) : fb;
    }

    onShownChanged: {
        if (shown && main) {
            main.refreshClips();
            main.refreshHotkeyInfo();
            draftDuration = main.durationSec;
            secInput.text = String(draftDuration);
        } else {
            recordingBind = false;
        }
    }

    Component.onCompleted: {
        if (main) {
            main.refreshClips();
            main.refreshHotkeyInfo();
            draftDuration = main.durationSec;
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

        var combo = mods.length > 0 ? (mods.join("+") + "+" + keyName) : keyName;
        popup.recordingBind = false;
        if (popup.main) {
            var sec = RH.clampDuration(secInput.text);
            popup.draftDuration = sec;
            secInput.text = String(sec);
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
        baseColor: ThemeBackend.base

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Math.round(Scaler.s(14))
            spacing: Math.round(Scaler.s(10))

            // Header + Armed switch
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(Scaler.s(8))

                PluginIcon {
                    text: "󰑙"
                    font.pixelSize: Math.round(Scaler.s(18))
                    color: popup.armed ? ThemeBackend.blue : ThemeBackend.subtext0
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    PluginText {
                        text: popup.tr("name", "Instant replay")
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(Scaler.s(14))
                        font.bold: true
                    }

                    PluginText {
                        text: popup.armed
                            ? (popup.tr("status_armed", "Buffering") + " • " + (popup.main ? popup.main.shortDurationLabel(popup.main.activeDuration) : "30s") + " • " + (popup.main && popup.main.activeStorage === "ram" ? "RAM" : "Disk"))
                            : popup.tr("status_off", "Standby")
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(Scaler.s(11))
                        color: popup.armed ? ThemeBackend.green : ThemeBackend.subtext0
                    }
                }

                PluginSwitch {
                    checked: popup.armed
                    accentColor: ThemeBackend.blue
                    onToggled: function(val) {
                        if (!popup.main) return;
                        if (val) popup.main.start();
                        else popup.main.stop();
                    }
                }
            }

            // Primary Save Replay button
            PluginButton {
                Layout.fillWidth: true
                implicitHeight: Math.round(Scaler.s(36))
                enabled: popup.armed && !(popup.main && popup.main.isSaving)
                icon: popup.savedFlash ? "󰄬" : "󰆓"
                text: popup.savedFlash
                    ? popup.tr("btn_saved", "Replay saved!")
                    : (popup.tr("btn_save_last", "Save last") + " " + (popup.main ? popup.main.shortDurationLabel(popup.main.durationSec) : "30s"))
                accentColor: popup.savedFlash ? ThemeBackend.green : ThemeBackend.blue
                textColor: ThemeBackend.crust
                onClicked: if (popup.main) popup.main.save()
            }

            // Default buffer length chips
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: durCol.implicitHeight + Math.round(Scaler.s(14))
                radius: ThemeBackend.borderRadius
                color: ThemeBackend.surface0

                ColumnLayout {
                    id: durCol
                    anchors.fill: parent
                    anchors.margins: Math.round(Scaler.s(8))
                    spacing: Math.round(Scaler.s(6))

                    PluginText {
                        text: popup.tr("popup_duration", "Default clip length")
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(Scaler.s(11))
                        font.bold: true
                        color: ThemeBackend.subtext0
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(Scaler.s(5))

                        Repeater {
                            model: RH.QUICK_DURATIONS

                            PluginButton {
                                required property int modelData
                                readonly property bool chosen: popup.main && popup.main.durationSec === modelData
                                Layout.fillWidth: true
                                implicitHeight: Math.round(Scaler.s(26))
                                horizontalPadding: Math.round(Scaler.s(4))
                                textFontSize: Math.round(Scaler.s(11))
                                text: popup.main ? popup.main.shortDurationLabel(modelData) : (modelData + "s")
                                accentColor: chosen ? ThemeBackend.blue : ThemeBackend.surface1
                                textColor: chosen ? ThemeBackend.crust : ThemeBackend.text
                                onClicked: {
                                    if (!popup.main) return;
                                    popup.main.setDuration(modelData);
                                    popup.draftDuration = modelData;
                                    secInput.text = String(modelData);
                                }
                            }
                        }
                    }
                }
            }

            // Clip Hotkey Binds section (1-step: pick seconds -> press key combo -> immediately bound & active!)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: bindsCol.implicitHeight + Math.round(Scaler.s(16))
                radius: ThemeBackend.borderRadius
                color: ThemeBackend.surface0

                ColumnLayout {
                    id: bindsCol
                    anchors.fill: parent
                    anchors.margins: Math.round(Scaler.s(8))
                    spacing: Math.round(Scaler.s(6))

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(Scaler.s(6))

                        PluginIcon {
                            text: "󰌌"
                            font.pixelSize: Math.round(Scaler.s(13))
                            color: ThemeBackend.blue
                        }

                        PluginText {
                            Layout.fillWidth: true
                            text: popup.tr("popup_binds", "Clip hotkeys")
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(Scaler.s(11))
                            font.bold: true
                            color: ThemeBackend.subtext0
                        }

                        PluginText {
                            visible: !!(popup.main && RH.wmLabel(popup.main.hotkeyWm) !== "")
                            text: popup.main ? RH.wmLabel(popup.main.hotkeyWm) : ""
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(Scaler.s(10))
                            color: ThemeBackend.subtext0
                        }
                    }

                    // Active binds list
                    Repeater {
                        model: popup.main ? popup.main.clipBinds : []

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: Math.round(Scaler.s(30))
                            radius: Math.max(4, ThemeBackend.borderRadius - 2)
                            color: ThemeBackend.surface1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Math.round(Scaler.s(8))
                                anchors.rightMargin: Math.round(Scaler.s(4))
                                spacing: Math.round(Scaler.s(6))

                                PluginText {
                                    Layout.fillWidth: true
                                    text: RH.formatCombo(modelData.combo)
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    implicitWidth: durBadge.implicitWidth + Math.round(Scaler.s(10))
                                    implicitHeight: Math.round(Scaler.s(20))
                                    radius: Math.max(4, ThemeBackend.borderRadius - 4)
                                    color: Qt.alpha(ThemeBackend.blue, 0.22)

                                    PluginText {
                                        id: durBadge
                                        anchors.centerIn: parent
                                        text: popup.main ? popup.main.shortDurationLabel(modelData.duration) : (modelData.duration + "s")
                                        textFormat: Text.PlainText
                                        font.pixelSize: Math.round(Scaler.s(10))
                                        font.bold: true
                                        color: ThemeBackend.blue
                                    }
                                }

                                PluginIconButton {
                                    icon: "󰅖"
                                    size: Math.round(Scaler.s(22))
                                    iconFontSize: Math.round(Scaler.s(12))
                                    accentColor: "transparent"
                                    textColor: ThemeBackend.red
                                    enabled: !(popup.main && popup.main.hotkeyBusy)
                                    onClicked: if (popup.main) popup.main.removeBind(modelData.combo)
                                }
                            }
                        }
                    }

                    // 1-step Add Bind row: [ seconds ] [ + Add hotkey / Press keys... ]
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(Scaler.s(6))
                        visible: !!(popup.main && popup.main.hotkeySupported)

                        Rectangle {
                            implicitWidth: Math.round(Scaler.s(68))
                            implicitHeight: Math.round(Scaler.s(32))
                            radius: ThemeBackend.borderRadius
                            color: ThemeBackend.surface1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Math.round(Scaler.s(6))
                                anchors.rightMargin: Math.round(Scaler.s(6))
                                spacing: 2

                                TextInput {
                                    id: secInput
                                    Layout.fillWidth: true
                                    text: String(popup.draftDuration)
                                    color: ThemeBackend.text
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: Math.round(Scaler.s(12))
                                    font.bold: true
                                    horizontalAlignment: TextInput.AlignRight
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true
                                    validator: IntValidator { bottom: 5; top: 300 }
                                    onTextEdited: {
                                        var n = parseInt(text, 10);
                                        if (!isNaN(n) && n >= 5 && n <= 300) popup.draftDuration = n;
                                    }
                                    onEditingFinished: {
                                        popup.draftDuration = RH.clampDuration(text);
                                        text = String(popup.draftDuration);
                                    }
                                }

                                PluginText {
                                    text: popup.tr("unit_s", "s")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    color: ThemeBackend.subtext0
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                onWheel: function(wheel) {
                                    popup.draftDuration = wheel.angleDelta.y > 0
                                        ? RH.nextDuration(popup.draftDuration)
                                        : RH.prevDuration(popup.draftDuration);
                                    secInput.text = String(popup.draftDuration);
                                }
                            }
                        }

                        PluginButton {
                            Layout.fillWidth: true
                            implicitHeight: Math.round(Scaler.s(32))
                            horizontalPadding: Math.round(Scaler.s(10))
                            textFontSize: Math.round(Scaler.s(11))
                            icon: popup.recordingBind ? "󰌌" : "󰐕"
                            text: popup.recordingBind
                                ? popup.tr("bind_press", "Press keys…")
                                : popup.tr("bind_add_btn", "Add hotkey")
                            accentColor: popup.recordingBind ? ThemeBackend.mauve : ThemeBackend.surface1
                            textColor: popup.recordingBind ? ThemeBackend.crust : ThemeBackend.text
                            enabled: !(popup.main && popup.main.hotkeyBusy)
                            onClicked: {
                                popup.recordingBind = !popup.recordingBind;
                                if (popup.recordingBind) keyCatcher.forceActiveFocus();
                            }
                        }
                    }

                    PluginText {
                        visible: !!(popup.main && popup.main.hotkeyStatus !== "")
                        Layout.fillWidth: true
                        text: popup.main ? popup.main.hotkeyStatus : ""
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(Scaler.s(10))
                        color: (popup.main && popup.main.hotkeyError) ? ThemeBackend.red : ThemeBackend.green
                        elide: Text.ElideRight
                    }
                }
            }

            // Recent replays header
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(Scaler.s(6))

                PluginText {
                    Layout.fillWidth: true
                    text: popup.tr("popup_recent", "Recent replays")
                    textFormat: Text.PlainText
                    font.pixelSize: Math.round(Scaler.s(12))
                    font.bold: true
                    color: ThemeBackend.subtext0
                }

                PluginIconButton {
                    icon: "󰝰"
                    size: Math.round(Scaler.s(26))
                    iconFontSize: Math.round(Scaler.s(14))
                    accentColor: ThemeBackend.surface0
                    textColor: ThemeBackend.text
                    onClicked: if (popup.main) popup.main.openFolder()
                }

                PluginIconButton {
                    icon: "󰑐"
                    size: Math.round(Scaler.s(26))
                    iconFontSize: Math.round(Scaler.s(14))
                    accentColor: ThemeBackend.surface0
                    textColor: ThemeBackend.text
                    onClicked: if (popup.main) popup.main.refreshClips()
                }
            }

            // Recent clips list
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: Math.round(Scaler.s(96))
                radius: ThemeBackend.borderRadius
                color: ThemeBackend.surface0
                clip: true

                PluginText {
                    anchors.centerIn: parent
                    visible: !popup.main || popup.main.recentClips.length === 0
                    text: popup.tr("popup_empty", "No saved replays yet")
                    textFormat: Text.PlainText
                    font.pixelSize: Math.round(Scaler.s(12))
                    color: ThemeBackend.subtext0
                }

                ListView {
                    anchors.fill: parent
                    anchors.margins: Math.round(Scaler.s(6))
                    spacing: Math.round(Scaler.s(4))
                    clip: true
                    model: popup.main ? popup.main.recentClips : []

                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        height: Math.round(Scaler.s(42))
                        radius: ThemeBackend.borderRadius
                        color: rowMa.containsMouse ? ThemeBackend.surface1 : "transparent"

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (popup.main) popup.main.openClip(modelData.path)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(Scaler.s(8))
                            anchors.rightMargin: Math.round(Scaler.s(6))
                            spacing: Math.round(Scaler.s(8))

                            PluginIcon {
                                text: "󰕧"
                                font.pixelSize: Math.round(Scaler.s(16))
                                color: ThemeBackend.blue
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                PluginText {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    elide: Text.ElideMiddle
                                }

                                PluginText {
                                    Layout.fillWidth: true
                                    text: modelData.timeText + "  •  " + modelData.sizeText
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(10))
                                    color: ThemeBackend.subtext0
                                    elide: Text.ElideRight
                                }
                            }

                            PluginIconButton {
                                icon: "󰐊"
                                size: Math.round(Scaler.s(26))
                                iconFontSize: Math.round(Scaler.s(14))
                                accentColor: ThemeBackend.surface1
                                textColor: ThemeBackend.text
                                onClicked: if (popup.main) popup.main.openClip(modelData.path)
                            }

                            PluginIconButton {
                                icon: "󰆴"
                                size: Math.round(Scaler.s(26))
                                iconFontSize: Math.round(Scaler.s(13))
                                accentColor: ThemeBackend.surface1
                                textColor: ThemeBackend.red
                                onClicked: if (popup.main) popup.main.deleteClip(modelData.path)
                            }
                        }
                    }
                }
            }
        }
    }
}
