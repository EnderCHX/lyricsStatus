pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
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
    readonly property bool translateLyrics: pluginData.translateLyrics === true
    readonly property int maxCharacters: Math.max(12, Number(pluginData.maxCharacters ?? 64))
    readonly property int maxTextWidth: Math.max(80, Number(pluginData.maxTextWidth ?? 320))

    readonly property string trackTitle: playerAvailable ? String(activePlayer.trackTitle || "") : ""
    readonly property string trackArtist: playerAvailable ? String(activePlayer.trackArtist || "") : ""
    readonly property var lyricLines: lyrics?.synced ? lyrics.lines : lyrics?.plainLines
    readonly property string originalLyric: {
        if (!lyrics || !Array.isArray(lyricLines))
            return "";
        if (lyrics.synced)
            return originalLineText(lyricLines[lyrics.activeIndex], true);
        for (const line of lyricLines) {
            const value = originalLineText(line, false);
            if (value)
                return value;
        }
        return "";
    }
    readonly property string lyricLine: translationFor(originalLyric) || originalLyric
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

    function originalLineText(line, synced) {
        const value = synced ? line?.x : line;
        return String(value || "").replace(/\s*\n\s*/g, " / ").trim();
    }

    function translationFor(original) {
        return translateLyrics ? translationCache.get(original) || "" : "";
    }

    // DMS replaces the arrays on the same controller when it loads or updates lyrics.
    // The active index changes much more often and must not restart the queue.
    property var translationCache: new Map()
    readonly property var translationQueue: new Set()
    property var activeTranslation: null
    property int translationFailures: 0
    readonly property var translationLines: {
        if (!translateLyrics || !subscription.active || !lyrics || lyrics.pending || lyrics.settling || lyrics.refreshPending)
            return null;
        if (lyrics.player !== undefined && lyrics.player !== activePlayer)
            return null;
        return lyricLines;
    }

    onTranslationLinesChanged: {
        if (activeTranslation) {
            const previous = activeTranslation;
            activeTranslation = null;
            previous.running = false;
            previous.destroy();
        }
        translationQueue.clear();
        translationCache = new Map();
        translationFailures = 0;
        // DMS can update synced, lines and plainLines together in one event.
        if (translationLines?.length)
            Qt.callLater(prepareTranslations);
    }

    function hasForeignText(text) {
        // Cased alphabets plus common scripts without case. Skip Han-only lines,
        // numbers and punctuation, which need no translation.
        return text.toLowerCase() !== text.toUpperCase()
            || /[\u05d0-\u05ea\u0620-\u064a\u066e-\u06d3\u0904-\u0d7f\u0e01-\u0e46\u1100-\u11ff\u3041-\u3096\u30a1-\u30fa\uac00-\ud7a3\uff66-\uff9d]/.test(text);
    }

    function parseTranslationResponse(payload) {
        try {
            const parts = JSON.parse(payload)?.[0];
            if (!Array.isArray(parts) || !parts.every(part => Array.isArray(part) && typeof part[0] === "string"))
                return "";
            return parts.map(part => part[0]).join("").trim();
        } catch (error) {
            return "";
        }
    }

    function prepareTranslations() {
        if (!translationLines)
            return;
        for (const line of translationLines) {
            const text = originalLineText(line, lyrics.synced);
            if (hasForeignText(text))
                translationQueue.add(text);
        }
        translateNext();
    }

    function translateNext() {
        if (!translationLines || activeTranslation || !translationQueue.size)
            return;
        const current = lyrics.synced ? originalLineText(translationLines[lyrics.activeIndex], true) : "";
        const text = translationQueue.has(current) ? current : translationQueue.values().next().value;
        translationQueue.delete(text);
        activeTranslation = translationProcess.createObject(root, {sourceText: text});
        activeTranslation.running = true;
    }

    function finishTranslation(process, exitCode) {
        if (process !== activeTranslation)
            return;
        const translated = exitCode === 0 ? parseTranslationResponse(process.output) : "";
        translationFailures = translated ? 0 : translationFailures + 1;
        if (translated && translated !== process.sourceText) {
            translationCache.set(process.sourceText, translated);
            translationCacheChanged();
        }
        activeTranslation = null;
        process.destroy();
        // Avoid launching curl for every remaining line when the service is down.
        if (translationFailures >= 3)
            translationQueue.clear();
        else
            translateNext();
    }

    Component {
        id: translationProcess

        Process {
            id: translationProc
            required property string sourceText
            property string output: ""

            // Keep lyrics out of process arguments and ignore user curl configuration.
            command: ["curl", "-q", "--fail", "--silent", "--max-time", "12", "--max-filesize", "65536", "--get",
                "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=zh-CN&dt=t",
                "--data-urlencode", "q@-"]
            stdinEnabled: true
            onStarted: {
                if (root.activeTranslation === translationProc)
                    translationProc.write(sourceText);
                stdinEnabled = false;
            }
            onRunningChanged: {
                // If curl cannot start, Quickshell never emits started or exited.
                if (!running && stdinEnabled && root.activeTranslation === translationProc) {
                    root.translationQueue.clear();
                    root.finishTranslation(translationProc, -1);
                }
            }
            stdout: StdioCollector {
                onStreamFinished: translationProc.output = text || ""
            }
            onExited: exitCode => root.finishTranslation(translationProc, exitCode)
        }
    }

    LyricsSubscription {
        id: subscription
        active: root.shouldSubscribe && LyricsService.allowed
    }

    component LyricText: Column {
        id: line

        required property int lineIndex
        required property string originalText
        property bool heading: false
        readonly property string translation: root.translationFor(originalText)
        readonly property bool highlighted: heading || (!!root.lyrics?.synced && lineIndex === root.lyrics.activeIndex)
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

        spacing: Theme.spacingXXS
        Accessible.role: seekable ? Accessible.Button : Accessible.StaticText
        Accessible.name: translation ? translation + "\n" + originalText : primary.text
        Accessible.onPressAction: playFromLine()

        StyledText {
            id: primary
            width: line.width
            text: line.translation || line.originalText || (line.heading ? root.statusLine || "No lyrics" : "")
            color: line.highlighted ? Theme.primary : Theme.surfaceText
            font.pixelSize: line.heading ? Theme.fontSizeLarge : Theme.fontSizeMedium
            font.weight: line.highlighted ? Font.DemiBold : Font.Normal
            font.underline: line.seekable && hover.hovered
            wrapMode: Text.Wrap
            Accessible.ignored: true
        }

        StyledText {
            width: line.width
            text: line.translation ? line.originalText : ""
            visible: text.length > 0
            color: Theme.surfaceVariantText
            font.pixelSize: line.heading ? Theme.fontSizeMedium : Theme.fontSizeSmall
            font.underline: primary.font.underline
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
                        originalText: root.originalLyric
                        heading: true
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
                        spacing: root.translateLyrics ? Theme.spacingS : Theme.spacingXS
                        model: root.lyricLines || []

                        delegate: LyricText {
                            required property var modelData
                            required property int index
                            lineIndex: index
                            width: ListView.view.width
                            originalText: root.originalLineText(modelData, root.lyrics?.synced)
                        }
                    }
                }
            }
        }
    }
}
