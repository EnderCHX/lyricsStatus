pragma Singleton
import QtQuick
import Quickshell.Services.Mpris

QtObject {
    property MprisPlayer player: MprisPlayer {}
    property MprisPlayer activePlayer: player
    readonly property bool refreshingPosition: false
    property int positionConsumers: 0
    function addPositionRef() { positionConsumers++; }
    function removePositionRef() { positionConsumers--; }
}
