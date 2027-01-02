pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import qs.Widgets as Widgets
import "../audio"

GridLayout {
    id: nowPlaying
    required property PlayerAudio audio
    required property Loader pickerHost
    required property string artUrl
    required property bool showing
    required property bool canReturn
    signal returnRequested()
    readonly property var player: audio.activePlayer

    component TrackLabel: StyledText {
        id: label

        visible: text.length > 0
        wrapMode: Text.NoWrap
        elide: Text.ElideRight

        MouseArea {
            id: hover
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            hoverEnabled: label.truncated
        }

        DTooltipHost {
            target: label
            hoverArea: hover
            multiline: true
            text: label.truncated ? label.text : ""
        }
    }

    // Move the controls below the track before the title gets squeezed to a few letters.
    readonly property bool stacked: width < artworkSlot.implicitWidth + transport.implicitWidth
        + 2 * columnSpacing + 7 * Theme.fontSizeLarge
    width: parent.width
    columns: stacked ? 2 : 3
    columnSpacing: Theme.spacingM
    rowSpacing: Theme.spacingS

    Item {
        id: artworkSlot
        implicitWidth: 52
        implicitHeight: implicitWidth

        Widgets.MediaArtwork {
            id: albumArt
            anchors.fill: parent
            cornerRadius: width / 2
            artUrl: nowPlaying.artUrl
            Accessible.ignored: true

            NumberAnimation on rotation {
                from: 0
                to: 360
                duration: 16000
                loops: Animation.Infinite
                running: albumArt.hasRenderedImage && albumArt.artUrl !== "" && !Theme.reduceMotion
                paused: running && (!nowPlaying.player?.isPlaying || !nowPlaying.showing || !albumArt.Window.window?.visible)
                onStopped: albumArt.rotation = 0
            }
        }

        // Keep the text and playback targets still while browsing the lyrics.
        DActionButton {
            anchors.centerIn: parent
            visible: nowPlaying.canReturn
            iconName: "my_location"
            tooltipText: "回到当前歌词"
            Accessible.name: tooltipText
            buttonSize: parent.width
            radius: albumArt.cornerRadius
            iconSize: 24
            backgroundColor: Qt.alpha(Theme.primaryContainer, albumArt.hasRenderedImage ? 0.8 : 1)
            iconColor: Theme.accentOnPrimaryContainer
            onClicked: nowPlaying.returnRequested()
        }
    }

    Column {
        id: trackInfo
        readonly property string title: String(nowPlaying.player?.trackTitle || "").trim().replace(/\s+/g, " ")
        readonly property string artist: String(nowPlaying.player?.trackArtist || "").trim().replace(/\s+/g, " ")

        Layout.fillWidth: true
        Layout.preferredWidth: 0

        TrackLabel {
            width: trackInfo.width
            text: trackInfo.title || trackInfo.artist
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Font.DemiBold
            color: Theme.surfaceText
        }

        TrackLabel {
            width: trackInfo.width
            text: trackInfo.title ? trackInfo.artist : ""
            font.pixelSize: Theme.fontSizeMedium
            color: Theme.surfaceVariantText
        }
    }

    RowLayout {
        id: transport
        Layout.columnSpan: nowPlaying.stacked ? 2 : 1
        Layout.alignment: Qt.AlignCenter
        spacing: Theme.spacingXS

        PlaybackSelector {
            audio: nowPlaying.audio
            panel: nowPlaying.pickerHost
        }

        DActionButton {
            iconName: "skip_previous"
            tooltipText: "上一首"
            Accessible.name: tooltipText
            buttonSize: 36
            iconSize: 22
            iconFilled: true
            iconColor: Theme.surfaceText
            enabled: !!nowPlaying.player?.canGoPrevious
            onClicked: nowPlaying.player?.previous()
        }

        DActionButton {
            iconName: nowPlaying.player?.isPlaying ? "pause" : "play_arrow"
            tooltipText: nowPlaying.player?.isPlaying ? "暂停" : "播放"
            Accessible.name: tooltipText
            buttonSize: 40
            iconSize: 24
            iconFilled: true
            backgroundColor: Theme.primary
            iconColor: Theme.onPrimary
            enabled: !!nowPlaying.player?.canTogglePlaying
            onClicked: nowPlaying.player?.togglePlaying()
        }

        DActionButton {
            iconName: "skip_next"
            tooltipText: "下一首"
            Accessible.name: tooltipText
            buttonSize: 36
            iconSize: 22
            iconFilled: true
            iconColor: Theme.surfaceText
            enabled: !!nowPlaying.player?.canGoNext
            onClicked: nowPlaying.player?.next()
        }

        PlaybackSelector {
            audio: nowPlaying.audio
            panel: nowPlaying.pickerHost
            devices: true
        }
    }
}
