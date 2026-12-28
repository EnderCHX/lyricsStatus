pragma Singleton
import QtQuick
import Quickshell.Services.Mpris

QtObject {
    property MprisPlayer player: MprisPlayer {}
    property MprisPlayer activePlayer: player
    readonly property bool refreshingPosition: false
}
