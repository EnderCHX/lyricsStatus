import QtQuick
import qs.Services

QtObject {
    property QtObject node
    property bool enabled: true
    readonly property bool active: enabled && !!node
    readonly property real peak: active ? node.level : 0

    onActiveChanged: AudioService.monitors += active ? 1 : -1
}
