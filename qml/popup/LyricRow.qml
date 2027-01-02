pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import "../lyrics"

Rectangle {
    id: line
    required property LyricSession session

    required property int lineIndex
    required property int activeLine
    required property string originalText
    signal played()
    readonly property string translation: line.session.translations.translationFor(originalText)
    readonly property bool highlighted: lineIndex === activeLine
    readonly property LyricStyle lineStyle: highlighted ? line.session.currentStyle
        : lineIndex < activeLine ? line.session.playedStyle : line.session.upcomingStyle
    readonly property var cue: line.session.timedLyrics ? line.session.lyricLines?.[lineIndex] : null
    readonly property bool seekable: session.canSeekLine(lineIndex)
    readonly property bool hovered: seekable && hover.hovered

    function playFromLine() {
        const player = line.session.activePlayer;
        if (!session.seekToLine(lineIndex))
            return;
        played();
        if (!player.isPlaying && player.canPlay)
            player.play();
    }

    implicitHeight: (secondary.visible ? secondary.y + secondary.height : primary.y + primary.height) + Theme.spacingXXS
    radius: Theme.cornerRadiusXS
    color: hovered ? Theme.onSurface_12 : "transparent"
    Accessible.role: seekable ? Accessible.Button : Accessible.StaticText
    Accessible.name: translation ? translation + "\n" + originalText : primary.text
    Accessible.onPressAction: playFromLine()

    KaraokeText {
        id: primary
        x: Theme.spacingXS
        y: Theme.spacingXXS
        width: Math.max(0, line.width - 2 * x)
        text: line.translation || line.originalText
        sweep: line.session.highlight
        isCurrent: line.highlighted
        normalColor: line.lineStyle.color
        pendingColor: line.session.upcomingStyle.color
        font.family: line.lineStyle.family || resolvedFontFamily
        font.pixelSize: line.lineStyle.size
        font.weight: line.lineStyle.weight
        horizontalAlignment: line.session.lyricAlignment
        wrapMode: Text.Wrap
        Accessible.ignored: true
    }

    KaraokeText {
        id: secondary
        x: primary.x
        y: primary.y + primary.height + Theme.spacingXXS
        width: primary.width
        text: line.translation ? line.originalText : ""
        visible: text.length > 0
        sweep: line.session.highlight
        isCurrent: line.highlighted
        normalColor: line.lineStyle.secondaryColor
        pendingColor: line.session.upcomingStyle.secondaryColor
        sungColor: line.lineStyle.color
        font.family: primary.font.family
        font.pixelSize: line.lineStyle.secondarySize
        horizontalAlignment: line.session.lyricAlignment
        wrapMode: Text.Wrap
        Accessible.ignored: true
    }

    HoverHandler {
        id: hover
        enabled: line.seekable
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        property var pressedPlayer
        property var pressedCue
        property bool wasHighlighted

        enabled: line.seekable
        gesturePolicy: TapHandler.DragThreshold
        onPressedChanged: {
            if (pressed) {
                pressedPlayer = line.session.activePlayer;
                pressedCue = line.cue;
                wasHighlighted = line.highlighted;
            }
        }
        onTapped: {
            if (pressedPlayer === line.session.activePlayer && pressedCue === line.cue && (!wasHighlighted || line.highlighted))
                line.playFromLine();
        }
    }
}
