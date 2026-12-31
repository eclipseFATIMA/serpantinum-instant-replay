import QtQuick
import QtQuick.Layouts
import qs.sdk

BarFace {
    id: root

    readonly property var main: plugin ? plugin.main : null
    readonly property var th: plugin ? plugin.theme : null
    readonly property bool armed: !!(main && (main.isRunning || main.isStarting))
    readonly property bool savedFlash: !!(main && main.justSaved)
    readonly property string durText: main ? main.shortDurationLabel(armed ? main.activeDuration : main.durationSec) : "30s"

    padding: root.s(12)
    tooltip: {
        if (!main) return "Instant replay";
        if (savedFlash) return main.tr("btn_saved", "Replay saved!");
        if (armed) return main.tr("status_armed", "Buffering") + " (" + durText + ")";
        return main.tr("name", "Instant replay") + " — " + main.tr("status_off", "Standby");
    }

    onClicked: togglePopup("replay")

    onRightClicked: {
        if (armed && main) main.save();
        else togglePopup("replay");
    }

    onMiddleClicked: {
        if (main) main.toggle();
    }

    RowLayout {
        visible: !root.isVertical
        spacing: Math.round(root.s(7))

        Rectangle {
            visible: root.armed && !root.savedFlash
            width: Math.round(root.s(8))
            height: Math.round(root.s(8))
            radius: width / 2
            color: root.th ? root.th.red : "#f38ba8"
        }

        PluginIcon {
            text: root.savedFlash ? "󰄬" : "󰑙"
            font.pixelSize: Math.round(root.s(19))
            color: root.savedFlash
                ? (root.th ? root.th.green : "#a6e3a1")
                : (root.armed ? (root.th ? root.th.blue : "#89b4fa") : (root.th ? root.th.text : "#cdd6f4"))
        }

        PluginText {
            visible: root.armed || root.savedFlash
            text: root.savedFlash ? (root.main ? root.main.tr("bar_saved", "Saved") : "Saved") : root.durText
            textFormat: Text.PlainText
            font.pixelSize: Math.round(root.s(13))
            font.bold: true
            color: root.savedFlash ? (root.th ? root.th.green : "#a6e3a1") : (root.th ? root.th.text : "#cdd6f4")
        }
    }

    ColumnLayout {
        visible: root.isVertical
        spacing: Math.round(root.s(4))

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            visible: root.armed && !root.savedFlash
            width: Math.round(root.s(7))
            height: Math.round(root.s(7))
            radius: width / 2
            color: root.th ? root.th.red : "#f38ba8"
        }

        PluginIcon {
            Layout.alignment: Qt.AlignHCenter
            text: root.savedFlash ? "󰄬" : "󰑙"
            font.pixelSize: Math.round(root.s(19))
            color: root.savedFlash
                ? (root.th ? root.th.green : "#a6e3a1")
                : (root.armed ? (root.th ? root.th.blue : "#89b4fa") : (root.th ? root.th.text : "#cdd6f4"))
        }
    }
}
