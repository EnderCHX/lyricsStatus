pragma Singleton
import QtQuick

QtObject {
    property string resolvedArtUrl: ""
    property bool ready: true
    function artReadyFor(player) { return !!player && ready && resolvedArtUrl !== ""; }
}
