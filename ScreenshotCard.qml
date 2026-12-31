import QtQuick
import QtQuick.Layouts
import qs.sdk
import "ReplayHelpers.js" as RH

SettingsCard {
    id: card

    readonly property var main: plugin ? plugin.main : null
    readonly property var th: plugin ? plugin.theme : null
    readonly property bool armed: !!(main && (main.isRunning || main.isStarting))
    readonly property bool savedFlash: !!(main && main.justSaved)

    function tr(key, fb) {
        return (plugin && plugin.t) ? plugin.t(key, fb) : fb;
    }

    function ps(v) {
        return plugin ? Math.round(plugin.s(v)) : Math.round(v);
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: bodyCol.implicitHeight + card.ps(24)

        ColumnLayout {
            id: bodyCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: card.ps(14)
            spacing: card.ps(10)

            RowLayout {
                Layout.fillWidth: true
                spacing: card.ps(10)

                PluginIcon {
                    text: "󰑙"
                    font.pixelSize: card.ps(20)
                    color: card.armed ? (card.th ? card.th.blue : "#89b4fa") : (card.th ? card.th.subtext0 : "#a6adc8")
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    PluginText {
                        Layout.fillWidth: true
                        text: card.tr("name", "Instant replay")
                        textFormat: Text.PlainText
                        font.pixelSize: card.ps(14)
                        font.bold: true
                    }

                    PluginText {
                        Layout.fillWidth: true
                        text: card.armed
                            ? (card.tr("status_armed", "Buffering") + " • " + (card.main ? card.main.shortDurationLabel(card.main.activeDuration) : "30s") + " • " + (card.main && card.main.activeStorage === "ram" ? "RAM" : "Disk"))
                            : card.tr("card_desc", "Rolling replay buffer (ShadowPlay / Medal style) using gpu-screen-recorder")
                        textFormat: Text.PlainText
                        font.pixelSize: card.ps(11)
                        color: card.armed ? (card.th ? card.th.green : "#a6e3a1") : (card.th ? card.th.subtext0 : "#a6adc8")
                        wrapMode: Text.WordWrap
                    }
                }

                PluginSwitch {
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    checked: card.armed
                    accentColor: card.th ? card.th.blue : "#89b4fa"
                    onToggled: function(val) {
                        if (!card.main) return;
                        if (val) card.main.start();
                        else card.main.stop();
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: card.ps(8)

                PluginButton {
                    Layout.fillWidth: true
                    implicitHeight: card.ps(34)
                    enabled: card.armed && !(card.main && card.main.isSaving)
                    opacity: enabled ? 1.0 : 0.55
                    icon: card.savedFlash ? "󰄬" : "󰆓"
                    text: card.savedFlash
                        ? card.tr("btn_saved", "Replay saved")
                        : (card.tr("btn_save_last", "Save last") + " " + (card.main ? card.main.shortDurationLabel(card.main.durationSec) : "30s"))
                    accentColor: {
                        if (card.savedFlash) return card.th ? card.th.green : "#a6e3a1";
                        if (!card.armed) return card.th ? card.th.surface1 : "#45475a";
                        return card.th ? card.th.blue : "#89b4fa";
                    }
                    textColor: (card.armed || card.savedFlash)
                        ? (card.th ? card.th.crust : "#11111b")
                        : (card.th ? card.th.subtext0 : "#a6adc8")
                    onClicked: if (card.main) card.main.save()
                }

                PluginButton {
                    implicitHeight: card.ps(34)
                    icon: "󰝰"
                    text: card.tr("btn_folder", "Replays")
                    accentColor: card.th ? card.th.surface1 : "#45475a"
                    textColor: card.th ? card.th.text : "#cdd6f4"
                    onClicked: if (card.main) card.main.openFolder()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: card.ps(6)

                Repeater {
                    model: RH.QUICK_DURATIONS

                    PluginButton {
                        required property int modelData
                        readonly property bool chosen: card.main && card.main.durationSec === modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: card.ps(28)
                        horizontalPadding: card.ps(6)
                        textFontSize: card.ps(11)
                        text: card.main ? card.main.shortDurationLabel(modelData) : (modelData + "s")
                        accentColor: chosen ? (card.th ? card.th.blue : "#89b4fa") : (card.th ? card.th.surface1 : "#45475a")
                        textColor: chosen ? (card.th ? card.th.crust : "#11111b") : (card.th ? card.th.text : "#cdd6f4")
                        onClicked: if (card.main) card.main.setDuration(modelData)
                    }
                }
            }

            PluginText {
                Layout.fillWidth: true
                text: card.tr("card_hotkey_hint", "Hotkey IPC:") + " " + (card.main ? card.main.ipcSaveCommand : "")
                textFormat: Text.PlainText
                font.pixelSize: card.ps(10)
                color: card.th ? card.th.subtext0 : "#a6adc8"
                elide: Text.ElideMiddle
            }
        }
    }
}
