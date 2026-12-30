import QtQuick
import QtQuick.Layouts
import qs
import qs.sdk
import "ReplayHelpers.js" as RH

SettingsCard {
    id: card

    readonly property var main: plugin ? plugin.main : null
    readonly property bool armed: !!(main && (main.isRunning || main.isStarting))
    readonly property bool savedFlash: !!(main && main.justSaved)

    function tr(key, fb) {
        return (plugin && plugin.t) ? plugin.t(key, fb) : fb;
    }

    function s(v) {
        return Scaler.s(v);
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: bodyCol.implicitHeight + Math.round(card.s(24))

        ColumnLayout {
            id: bodyCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.round(card.s(14))
            spacing: Math.round(card.s(10))

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(card.s(10))

                PluginIcon {
                    text: "󰑙"
                    font.pixelSize: Math.round(card.s(20))
                    color: card.armed ? ThemeBackend.blue : ThemeBackend.subtext0
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    PluginText {
                        text: card.tr("name", "Instant replay")
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(card.s(14))
                        font.bold: true
                    }

                    PluginText {
                        Layout.fillWidth: true
                        text: card.armed
                            ? (card.tr("status_armed", "Buffering") + " • " + (card.main ? card.main.shortDurationLabel(card.main.activeDuration) : "30s") + " • " + (card.main && card.main.activeStorage === "ram" ? "RAM" : "Disk"))
                            : card.tr("card_desc", "Rolling replay buffer (ShadowPlay / Medal style) using gpu-screen-recorder")
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(card.s(11))
                        color: card.armed ? ThemeBackend.green : ThemeBackend.subtext0
                        wrapMode: Text.WordWrap
                    }
                }

                PluginSwitch {
                    checked: card.armed
                    accentColor: ThemeBackend.blue
                    onToggled: function(val) {
                        if (!card.main) return;
                        if (val) card.main.start();
                        else card.main.stop();
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(card.s(8))

                PluginButton {
                    Layout.fillWidth: true
                    implicitHeight: Math.round(card.s(34))
                    enabled: card.armed && !(card.main && card.main.isSaving)
                    icon: card.savedFlash ? "󰄬" : "󰆓"
                    text: card.savedFlash
                        ? card.tr("btn_saved", "Replay saved!")
                        : (card.tr("btn_save_last", "Save last") + " " + (card.main ? card.main.shortDurationLabel(card.armed ? card.main.activeDuration : card.main.durationSec) : "30s"))
                    accentColor: card.savedFlash ? ThemeBackend.green : ThemeBackend.blue
                    textColor: ThemeBackend.crust
                    onClicked: if (card.main) card.main.save()
                }

                PluginButton {
                    implicitHeight: Math.round(card.s(34))
                    icon: "󰝰"
                    text: card.tr("btn_folder", "Replays")
                    accentColor: ThemeBackend.surface1
                    textColor: ThemeBackend.text
                    onClicked: if (card.main) card.main.openFolder()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(card.s(6))

                Repeater {
                    model: RH.QUICK_DURATIONS

                    PluginButton {
                        required property int modelData
                        readonly property bool chosen: card.main && card.main.durationSec === modelData
                        Layout.fillWidth: true
                        implicitHeight: Math.round(card.s(28))
                        horizontalPadding: Math.round(card.s(6))
                        textFontSize: Math.round(card.s(11))
                        text: card.main ? card.main.shortDurationLabel(modelData) : (modelData + "s")
                        accentColor: chosen ? ThemeBackend.blue : ThemeBackend.surface1
                        textColor: chosen ? ThemeBackend.crust : ThemeBackend.text
                        onClicked: if (card.main) card.main.setDuration(modelData)
                    }
                }
            }

            PluginText {
                Layout.fillWidth: true
                text: card.tr("card_hotkey_hint", "Hotkey IPC:") + " " + (card.main ? card.main.ipcSaveCommand : "")
                textFormat: Text.PlainText
                font.pixelSize: Math.round(card.s(10))
                color: ThemeBackend.subtext0
                elide: Text.ElideMiddle
            }
        }
    }
}
