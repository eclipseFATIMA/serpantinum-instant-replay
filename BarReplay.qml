import QtQuick
import QtQuick.Layouts
import qs
import qs.sdk

BarFace {
    id: root

    readonly property var main: plugin ? plugin.main : null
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

    // Left click opens the Replay menu popup; Right click saves clip instantly when armed; Middle click toggles buffer
    onClicked: {
        togglePopup("replay");
    }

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
            id: recDot
            visible: root.armed && !root.savedFlash
            width: Math.round(root.s(8))
            height: Math.round(root.s(8))
            radius: width / 2
            color: ThemeBackend.red

            SequentialAnimation on opacity {
                running: root.armed && !root.savedFlash && root.visible && !root.isPreview
                loops: Animation.Infinite
                onRunningChanged: if (!running) recDot.opacity = 1.0
                NumberAnimation { to: 0.3; duration: 750; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
            }
        }

        PluginIcon {
            text: root.savedFlash ? "󰄬" : "󰑙"
            font.pixelSize: Math.round(root.s(19))
            color: root.savedFlash ? ThemeBackend.green : (root.armed ? ThemeBackend.blue : ThemeBackend.text)
        }

        PluginText {
            visible: root.armed || root.savedFlash
            text: root.savedFlash ? (root.main ? root.main.tr("bar_saved", "Saved") : "Saved") : root.durText
            textFormat: Text.PlainText
            font.pixelSize: Math.round(root.s(13))
            font.bold: true
            color: root.savedFlash ? ThemeBackend.green : ThemeBackend.text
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
            color: ThemeBackend.red
        }

        PluginIcon {
            Layout.alignment: Qt.AlignHCenter
            text: root.savedFlash ? "󰄬" : "󰑙"
            font.pixelSize: Math.round(root.s(19))
            color: root.savedFlash ? ThemeBackend.green : (root.armed ? ThemeBackend.blue : ThemeBackend.text)
        }
    }
}
