pragma Singleton
import QtQuick

QtObject {
    readonly property int mediaLyricsLoadingDelay: 300
    readonly property int mediaLyricsPositionProbeInterval: 5000
    readonly property int mediaLyricsPositionSettleInterval: 1000
    readonly property real mediaLyricsPositionTolerance: 0.05
    readonly property real mediaLyricsWholeSecondSlack: 0.005
    readonly property real mediaLyricsTrackStartSlack: 5
    readonly property int mediaLyricsRestartHold: 1500
    readonly property real lyricsMoveMin: 0.4
    readonly property real lyricsMoveMax: 1
    readonly property real lyricsMoveShare: 0.3
    readonly property real lyricsLineLeadIn: 0.4
}
