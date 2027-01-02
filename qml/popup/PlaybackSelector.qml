pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "../audio"

DActionButton {
    id: triggerButton
    required property PlayerAudio audio

    required property Loader panel
    property bool devices: false
    readonly property var current: devices ? audio.sink : audio.activePlayer
    readonly property bool expanded: panel.sourceComponent === pickerComponent
    readonly property string label: devices ? "播放设备" : "收听来源"

    function nameFor(item) {
        if (devices)
            return AudioService.displayName(item) || "未知设备";
        return item?.identity || item?.desktopEntry || "未知播放器";
    }

    iconName: devices ? AudioService.sinkIcon(current) : "assistant_device"
    buttonSize: 32
    iconSize: 20
    backgroundColor: expanded ? Theme.primaryContainer : "transparent"
    iconColor: expanded ? Theme.accentOnPrimaryContainer : Theme.surfaceVariantText
    tooltipText: "切换" + label + (current ? "（当前：" + nameFor(current) + "）" : "")
    Accessible.name: tooltipText
    Accessible.expanded: expanded
    onClicked: panel.sourceComponent = expanded ? null : pickerComponent

    Component {
        id: pickerComponent

        PlaybackPicker {
            audio: triggerButton.audio
            devices: triggerButton.devices
            label: triggerButton.label
            selected: triggerButton.current
            nameFor: triggerButton.nameFor
            onDismissed: {
                triggerButton.panel.sourceComponent = null;
                triggerButton.forceActiveFocus();
            }
        }
    }
}
