pragma Singleton
import QtQuick
import Quickshell.Services.Mpris

QtObject {
    property MprisPlayer player: MprisPlayer {}
    property MprisPlayer activePlayer: player
    property list<MprisPlayer> availablePlayers: [player]
    property int selections: 0
    function isIdle(candidate) { return candidate.playbackState === MprisPlaybackState.Stopped; }
    function setActivePlayer(candidate) {
        selections++;
        activePlayer = candidate;
    }

    property bool refreshingPosition: false
    function refreshPosition(candidate) {
        refreshingPosition = true;
        candidate.positionChanged();
        refreshingPosition = false;
    }
    property int positionConsumers: 0
    function addPositionRef() { positionConsumers++; }
    function removePositionRef() { positionConsumers--; }
}
