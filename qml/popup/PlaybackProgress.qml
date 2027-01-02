pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Widgets as Widgets
import "../lyrics"

Loader {
    id: strip
    required property PlaybackClock clock
    required property bool showing
    signal seeked()
    readonly property var player: clock.activePlayer

    // Include the spacing above and below the thin track in the drag target.
    width: parent.width
    height: Math.max(24, 2 * Theme.spacingS + 8)
    active: showing && clock.duration > 0

    // DSeekbar holds a pending position until release. Drop the grab and preview on track changes.
    function discardSeek() {
        const bar = item as Widgets.DSeekbar;
        if (bar && (bar.isSeeking || bar.committedSeekRatio >= 0)) {
            sourceComponent = null;
            sourceComponent = seekControl;
        }
    }

    onPlayerChanged: discardSeek()
    Connections {
        target: strip.player
        function onTrackChanged() { strip.discardSeek(); }
        function onCanSeekChanged() { strip.discardSeek(); }
    }

    Widgets.DDivider {
        anchors.verticalCenter: parent.verticalCenter
        visible: !strip.active
        color: Qt.alpha(Theme.surfaceText, 0.12)
    }

    sourceComponent: Component {
        id: seekControl

        Widgets.DSeekbar {
            id: seekbar
            activePlayer: strip.player
            stableLength: strip.clock.duration
            Component.onCompleted: ++strip.clock.progressUsers
            Component.onDestruction: --strip.clock.progressUsers
            value: isSeeking && seekPreviewRatio >= 0 ? seekPreviewRatio : ratioForPosition(strip.clock.position)
            enabled: !!activePlayer?.canSeek
            Accessible.name: "播放进度"
            showHandle: canSeek
            handleSize: 10
            handleDragWidth: 4
            handleDragHeight: 16
            handleGap: 3
            waveLineWidth: 3
            onCommittedSeekRatioChanged: {
                if (committedSeekRatio >= 0) {
                    // DSeekbar normally holds the preview until Quickshell catches up,
                    // which may never happen on a player that omits Seeked.
                    strip.clock.reset(Math.max(0.1, committedSeekRatio * stableLength), false);
                    strip.seeked();
                }
            }

            function formatTime(seconds) {
                return Math.floor(seconds / 60) + ":" + String(Math.floor(seconds % 60)).padStart(2, "0");
            }

            Rectangle {
                visible: seekbar.isSeeking
                x: Math.max(0, Math.min(parent.width - width, seekbar.value * parent.width - width / 2))
                y: -height
                width: timeLabel.implicitWidth + 2 * Theme.spacingS
                height: timeLabel.implicitHeight + Theme.spacingXS
                radius: height / 2
                color: Theme.primaryContainer

                StyledText {
                    id: timeLabel
                    objectName: "seekTime"
                    anchors.centerIn: parent
                    text: visible ? seekbar.formatTime(seekbar.positionForRatio(seekbar.value))
                        + " / " + seekbar.formatTime(seekbar.stableLength) : ""
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.accentOnPrimaryContainer
                    Accessible.ignored: true
                }
            }
        }
    }
}
