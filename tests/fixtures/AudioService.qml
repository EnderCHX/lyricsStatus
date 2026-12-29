pragma Singleton
import QtQuick

QtObject {
    property bool pipewireReady: true
    property QtObject output: QtObject {
        property real level: 0
        property var levels: null
    }
    property QtObject sink: output
    property int monitors: 0
}
