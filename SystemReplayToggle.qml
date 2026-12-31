import QtQuick
import qs.sdk

QuickToggle {
    id: root

    readonly property var main: plugin ? plugin.main : null
    readonly property var th: plugin ? plugin.theme : null
    readonly property bool armed: !!(main && (main.isRunning || main.isStarting))
    readonly property bool savedFlash: !!(main && main.justSaved)

    checked: armed || savedFlash
    icon: savedFlash ? "󰄬" : (armed ? "󰆓" : "󰑙")
    text: {
        if (!main) return "30s";
        if (savedFlash) return main.tr("bar_saved", "Saved");
        return main.shortDurationLabel(armed ? main.activeDuration : main.durationSec);
    }
    color: savedFlash ? (th ? th.green : "#a6e3a1") : (th ? th.blue : "#89b4fa")

    onClicked: {
        if (!main) return;
        if (armed) main.save();
        else main.start();
    }

    onRightClicked: {
        if (!main) return;
        if (armed) main.stop();
        else if (plugin && plugin.popups) plugin.popups.toggle("replay");
    }
}
