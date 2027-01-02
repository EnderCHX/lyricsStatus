pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import "../audio"

Item {
    id: waveform
    required property WaveformMonitor monitor
    required property bool background
    readonly property int barCount: background ? Math.max(6, Math.min(monitor.capacity, Math.round(width / 6))) : 6
    readonly property real pitch: width / barCount

    opacity: background ? 0.20 : 1
    Accessible.ignored: true

    Repeater {
        model: waveform.barCount
        delegate: Rectangle {
            required property int index
            readonly property real level: waveform.monitor.samples[waveform.barCount - 1 - index] ?? 0

            x: (index + 0.5) * waveform.pitch - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: waveform.pitch * 0.68
            height: Math.min(waveform.height, Math.max(waveform.background ? 0 : 2, Math.round(level * waveform.height)))
            radius: width / 2
            color: Theme.primary

            Behavior on height {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 50; easing.type: Easing.OutQuad }
            }
        }
    }
}
