pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Services
import qs.Modules.Plugins
import qs.DCommon.Widgets
import qs.Widgets as Widgets

PluginComponent {
    id: root

    pluginId: "lyricsStatus"

    readonly property var activePlayer: MprisController.activePlayer
    readonly property var lyrics: LyricsService.controller
    readonly property bool playerAvailable: !!activePlayer
    readonly property bool playing: playerAvailable && activePlayer.isPlaying
    readonly property bool shouldSubscribe: playerAvailable && (!onlyWhenPlaying || playing)

    readonly property bool onlyWhenPlaying: pluginData.onlyWhenPlaying ?? false
    readonly property bool showIcon: pluginData.showIcon ?? true
    readonly property bool showLoading: pluginData.showLoading ?? true
    readonly property bool showFallbackTitle: pluginData.showFallbackTitle ?? true
    readonly property int maxCharacters: Math.max(12, Number(pluginData.maxCharacters ?? 64))
    readonly property int maxTextWidth: Math.max(80, Number(pluginData.maxTextWidth ?? 320))

    readonly property string trackTitle: playerAvailable ? String(activePlayer.trackTitle || "") : ""
    readonly property string trackArtist: playerAvailable ? String(activePlayer.trackArtist || "") : ""
    readonly property string trackKey: playerAvailable ? (trackTitle + "\u0000" + trackArtist) : ""
    readonly property string currentLine: {
        if (!lyrics || !lyrics.synced)
            return "";

        const index = Number(lyrics.activeIndex ?? -1);
        const line = index >= 0 && Array.isArray(lyrics.lines) && index < lyrics.lines.length ? lyrics.lines[index] : null;
        return String(line?.x || "").replace(/\s*\n\s*/g, " / ").trim();
    }
    readonly property string plainLine: {
        if (!lyrics || lyrics.synced || !Array.isArray(lyrics.plainLines))
            return "";
        for (const line of lyrics.plainLines) {
            const value = String(line || "").trim();
            if (value)
                return value;
        }
        return "";
    }
    readonly property string lyricLine: currentLine || plainLine
    readonly property string statusLine: {
        if (!playerAvailable)
            return "";
        if (showLoading && lyrics?.pending)
            return "Loading lyrics…";
        if (lyricLine)
            return lyricLine;
        if (showFallbackTitle)
            return trackTitle || trackArtist || "";
        return "";
    }
    readonly property string displayText: {
        if (statusLine.length <= maxCharacters)
            return statusLine;
        return statusLine.slice(0, Math.max(1, maxCharacters - 1)).replace(/\s+$/, "") + "…";
    }
    readonly property bool shouldDisplay: playerAvailable && displayText.length > 0 && shouldSubscribe
    readonly property int effectiveIconSize: Theme.barIconSize(root.barThickness, -4, root.barConfig?.maximizeWidgetIcons, root.barConfig?.iconScale)

    LyricsSubscription {
        active: root.shouldSubscribe && LyricsService.allowed
    }

    component LyricText: StyledText {
        id: line

        required property int lineIndex
        readonly property var cue: root.lyrics?.synced ? root.lyrics.lines?.[lineIndex] : null
        readonly property bool seekable: root.playerAvailable && !!root.lyrics?.canSeekLines
            && root.lyrics.player === root.activePlayer && !root.lyrics.settling
            && Number.isFinite(cue?.t) && cue.t >= 0 && !!cue.x?.trim()

        function playFromLine() {
            if (!seekable)
                return;
            const player = root.activePlayer;
            if (root.lyrics.seekToLine(lineIndex) && !player.isPlaying && player.canPlay)
                player.play();
        }

        font.underline: seekable && hover.hovered
        wrapMode: Text.Wrap
        Accessible.role: seekable ? Accessible.Button : Accessible.StaticText
        Accessible.name: text
        Accessible.onPressAction: playFromLine()

        HoverHandler {
            id: hover
            enabled: line.seekable
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            property var pressedPlayer
            property var pressedCue

            enabled: line.seekable
            gesturePolicy: TapHandler.DragThreshold
            onPressedChanged: {
                if (pressed) {
                    pressedPlayer = root.activePlayer;
                    pressedCue = line.cue;
                }
            }
            onTapped: {
                if (pressedPlayer === root.activePlayer && pressedCue === line.cue)
                    line.playFromLine();
            }
        }
    }

    horizontalBarPill: Component {
        Item {
            id: horizontal

            readonly property real textWidth: Math.min(lyricText.implicitWidth, root.maxTextWidth)
            implicitWidth: root.shouldDisplay ? contentRow.implicitWidth : 0
            implicitHeight: contentRow.implicitHeight

            Row {
                id: contentRow
                spacing: Theme.spacingXS
                anchors.verticalCenter: parent.verticalCenter

                DIcon {
                    name: "lyrics"
                    size: root.effectiveIconSize
                    color: Theme.widgetTextColor
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.showIcon
                }

                StyledText {
                    id: lyricText
                    text: root.displayText
                    width: horizontal.textWidth
                    color: Theme.widgetTextColor
                    font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale, root.barConfig?.maximizeWidgetText)
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    verticalBarPill: Component {
        Item {
            id: vertical

            implicitWidth: root.showIcon ? Math.max(root.effectiveIconSize, verticalText.implicitWidth) : verticalText.implicitWidth
            implicitHeight: root.shouldDisplay ? iconColumn.implicitHeight : 0

            Column {
                id: iconColumn
                spacing: Theme.spacingXXS
                anchors.horizontalCenter: parent.horizontalCenter

                DIcon {
                    name: "lyrics"
                    size: root.effectiveIconSize
                    color: Theme.widgetTextColor
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.showIcon
                }

                StyledText {
                    id: verticalText
                    text: root.displayText
                    width: Math.min(root.maxTextWidth, 128)
                    color: Theme.widgetTextColor
                    font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale, root.barConfig?.maximizeWidgetText)
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }

    popoutWidth: 420
    popoutContent: Component {
        Item {
            id: popoutSurface

            // Keep the text rectangle inside the cover's rounded corners, even at the end of the list.
            readonly property real contentInset: Math.max(Theme.spacingM, Math.ceil(Math.min(Theme.windowRadius, width / 2) / 3))
            implicitHeight: popoutColumn.implicitHeight + 2 * contentInset

            Widgets.MediaArtBackdrop {
                anchors.fill: parent
                activePlayer: root.activePlayer
                artUrl: root.playerAvailable && TrackArtService.artReadyFor(root.activePlayer) ? TrackArtService.resolvedArtUrl : ""
                radius: Theme.windowRadius
            }

            PopoutComponent {
                id: popoutColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: popoutSurface.contentInset
                clip: true
                headerText: "Lyrics"
                detailsText: root.trackArtist ? root.trackTitle + " · " + root.trackArtist : root.trackTitle

                headerActions: Component {
                    Row {
                        spacing: Theme.spacingXS

                        DActionButton {
                            iconName: "skip_previous"
                            tooltipText: "上一首"
                            Accessible.name: tooltipText
                            buttonSize: 36
                            enabled: !!root.activePlayer?.canGoPrevious
                            onClicked: root.activePlayer?.previous()
                        }

                        DActionButton {
                            iconName: root.playing ? "pause" : "play_arrow"
                            tooltipText: root.playing ? "暂停" : "播放"
                            Accessible.name: tooltipText
                            buttonSize: 36
                            backgroundColor: Theme.primary
                            iconColor: Theme.onPrimary
                            enabled: !!root.activePlayer?.canTogglePlaying
                            onClicked: root.activePlayer?.togglePlaying()
                        }

                        DActionButton {
                            iconName: "skip_next"
                            tooltipText: "下一首"
                            Accessible.name: tooltipText
                            buttonSize: 36
                            enabled: !!root.activePlayer?.canGoNext
                            onClicked: root.activePlayer?.next()
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: Theme.spacingS

                    LyricText {
                        width: parent.width
                        lineIndex: root.lyrics?.activeIndex ?? -1
                        text: root.lyricLine || root.statusLine || "No lyrics"
                        color: Theme.primary
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Font.DemiBold
                    }

                    StyledText {
                        width: parent.width
                        text: root.lyrics?.state === "error" ? "Lyrics provider unavailable" : (root.lyrics?.state === "none" ? "No lyrics found" : "")
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        visible: text.length > 0
                        wrapMode: Text.Wrap
                    }

                    ListView {
                        width: parent.width
                        height: Math.min(contentHeight, 360)
                        clip: true
                        spacing: Theme.spacingXS
                        model: root.lyrics?.synced ? (root.lyrics.lines || []) : (root.lyrics?.plainLines || [])

                        delegate: LyricText {
                            required property var modelData
                            required property int index
                            lineIndex: index
                            width: ListView.view.width
                            text: root.lyrics?.synced ? String(modelData.x || "").replace(/\s*\n\s*/g, " / ") : String(modelData || "")
                            color: root.lyrics?.synced && index === root.lyrics.activeIndex ? Theme.primary : Theme.surfaceText
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: root.lyrics?.synced && index === root.lyrics.activeIndex ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }
    }
}
