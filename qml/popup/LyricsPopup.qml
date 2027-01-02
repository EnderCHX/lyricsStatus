pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Widgets as Widgets
import "../lyrics"
import "../audio"

Item {
    id: popoutSurface
    required property LyricSession session
    required property PlayerAudio audio

    property var parentPopout: null
    readonly property bool showing: visible && (parentPopout?.shouldBeVisible ?? true)
    // Extend the cover into half of PluginPopout's padding on all four sides.
    readonly property real halfPadding: PopoutMetrics.contentPadding / 2
    // Keep the text rectangle inside the cover's rounded corners, even at the end of the list.
    readonly property real contentInset: Math.max(Theme.spacingM, Math.ceil(Math.min(backdrop.radius, backdrop.width / 2) / 3))
    // A short or missing transcript still needs enough room to choose a player or output.
    implicitHeight: Math.max(popoutColumn.implicitHeight, selectionPanel.item
        ? selectionPanel.y - popoutColumn.y + selectionPanel.height : 0) + 2 * (contentInset - halfPadding)
    Component.onCompleted: ++popoutSurface.audio.popouts
    Component.onDestruction: --popoutSurface.audio.popouts
    onShowingChanged: if (!showing) selectionPanel.sourceComponent = null

    // The user can move focus back to the transport while the picker is open.
    Keys.onEscapePressed: event => {
        event.accepted = !!selectionPanel.item;
        if (event.accepted)
            selectionPanel.sourceComponent = null;
    }

    Widgets.MediaArtBackdrop {
        id: backdrop
        anchors.fill: parent
        anchors.margins: -popoutSurface.halfPadding
        activePlayer: popoutSurface.session.activePlayer
        artUrl: popoutSurface.session.playerAvailable && TrackArtService.artReadyFor(popoutSurface.session.activePlayer) ? TrackArtService.resolvedArtUrl : ""
        radius: Math.max(0, Theme.windowRadius - popoutSurface.halfPadding)
    }

    Column {
        id: popoutColumn
        anchors.left: backdrop.left
        anchors.right: backdrop.right
        anchors.top: backdrop.top
        anchors.margins: popoutSurface.contentInset
        clip: true

        NowPlaying {
            audio: popoutSurface.audio
            pickerHost: selectionPanel
            artUrl: backdrop.artUrl
            showing: popoutSurface.showing
            canReturn: transcript.browsing && transcript.activeLine >= 0
            onReturnRequested: transcript.resumeFollowing()
        }

        PlaybackProgress {
            id: progressStrip
            clock: popoutSurface.session.clock
            showing: popoutSurface.showing
            onSeeked: if (popoutSurface.session.timedLyrics) transcript.resetFollowing()
        }

        StyledText {
            width: parent.width
            visible: transcript.count === 0
            text: popoutSurface.session.lyrics?.state === "error" ? "Lyrics provider unavailable"
                : popoutSurface.session.lyrics?.state === "none" ? "No lyrics found" : popoutSurface.session.statusLine || "No lyrics"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
            horizontalAlignment: popoutSurface.session.lyricAlignment
            wrapMode: Text.Wrap
        }

        LyricsList {
            id: transcript
            session: popoutSurface.session
            width: parent.width
            enabled: !selectionPanel.item
            showing: visible && popoutSurface.showing
            // Express the whole popout's midpoint in list coordinates, including the header.
            popupCenterY: Math.max(0, popoutSurface.height / 2 - popoutColumn.y - y)
        }
    }

    // Keep the transport and seek bar accessible. A tap on the lyrics only dismisses the list.
    MouseArea {
        visible: !!selectionPanel.item
        anchors.fill: backdrop
        anchors.topMargin: selectionPanel.y - backdrop.y
        onClicked: selectionPanel.sourceComponent = null
    }

    Loader {
        id: selectionPanel
        x: popoutColumn.x
        y: popoutColumn.y + progressStrip.y + progressStrip.height
        width: popoutColumn.width
        focus: !!item
    }
}
