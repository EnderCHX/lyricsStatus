import QtQuick
import qs.Services

QtObject {
    objectName: "peakMonitor"
    property QtObject node
    property bool enabled: true
    readonly property bool active: enabled && !!node
    readonly property var peaks: active ? node.levels ?? [node.level] : []
    readonly property real peak: Math.max(0, ...peaks)

    onActiveChanged: AudioService.monitors += active ? 1 : -1
}
