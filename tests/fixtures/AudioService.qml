pragma Singleton
import QtQuick

QtObject {
    property bool pipewireReady: true
    property QtObject output: QtObject {
        property bool isSink: true
        property bool isStream: false
        property bool audio: true
        property var properties: ({"object.serial": "421"})
        property string name: "扬声器"
        property string icon: "speaker"
        property real level: 0
        property var levels: null
    }
    property QtObject sink: output
    property var outputs: [output]
    property int selections: 0
    property int refs: 0
    function addRef() { refs++; }
    function removeRef() { refs--; }
    function getAvailableSinks() { return pipewireReady ? outputs : []; }
    function displayName(node) { return node?.name ?? ""; }
    function sinkIcon(node) { return node?.icon ?? "speaker"; }
    function setSink(node) {
        selections++;
        sink = node;
        return true;
    }

    property int monitors: 0
}
