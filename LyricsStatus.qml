pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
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
    // Existing installations inherit DMS's audio preference until the user makes a local choice.
    readonly property bool showVisualizer: (pluginData.showVisualizer ?? SettingsData.audioVisualizerEnabled) === true
    readonly property string visualizerPosition: {
        const position = pluginData.visualizerPosition;
        return position === "right" || position === "background" ? position : "left";
    }
    readonly property bool showLoading: pluginData.showLoading ?? true
    readonly property bool showFallbackTitle: pluginData.showFallbackTitle ?? true
    readonly property bool translateLyrics: pluginData.translateLyrics === true

    // DMS can cache the plugin directory listing across hot reloads. Keep this
    // inline so existing installations can load it without a shell restart.
    component LyricStyle: QtObject {
        property bool current: false
        required property var overrides
        property int minimumSize: 10
        property int maximumSize: 48
        property int defaultSize: current ? Theme.fontSizeLarge : Theme.fontSizeMedium
        property color defaultColor: current ? Theme.primary : Theme.surfaceText
        property int weight: current ? Font.DemiBold : Font.Normal

        readonly property bool customSize: Number.isInteger(overrides?.size)
            && overrides.size >= minimumSize && overrides.size <= maximumSize
        readonly property bool customColor: typeof overrides?.color === "string"
            && /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(overrides.color)
        readonly property string requestedFamily: typeof overrides?.family === "string" ? overrides.family : ""
        readonly property string family: requestedFamily && Qt.fontFamilies().includes(requestedFamily) ? requestedFamily : ""
        readonly property int size: customSize ? overrides.size : defaultSize
        readonly property color color: customColor ? overrides.color : defaultColor
        readonly property int secondarySize: customSize ? Math.round(size * 0.85) : current ? Theme.fontSizeMedium : Theme.fontSizeSmall
        readonly property color secondaryColor: customColor ? color : Theme.surfaceVariantText
    }

    readonly property LyricStyle barStyle: LyricStyle {
        overrides: root.pluginData.barLyricStyle
        minimumSize: 8
        maximumSize: 32
        defaultSize: root.textSize
        defaultColor: Theme.widgetTextColor
        weight: Font.Medium
    }
    readonly property LyricStyle playedStyle: LyricStyle { overrides: root.pluginData.playedLyricStyle }
    readonly property LyricStyle currentStyle: LyricStyle { current: true; overrides: root.pluginData.currentLyricStyle }
    readonly property LyricStyle upcomingStyle: LyricStyle { overrides: root.pluginData.upcomingLyricStyle }
    readonly property int lyricAlignment: {
        switch (pluginData.lyricAlignment) {
        case "center": return Text.AlignHCenter;
        case "right": return Text.AlignRight;
        default: return Text.AlignLeft;
        }
    }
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
        required property int activeLine
        required property string originalText
        signal played()
        readonly property string translation: root.translationFor(originalText)
        readonly property bool highlighted: lineIndex === activeLine
        readonly property LyricStyle lineStyle: highlighted ? root.currentStyle
            : lineIndex < activeLine ? root.playedStyle : root.upcomingStyle
        readonly property var cue: root.lyrics?.synced ? root.lyrics.lines?.[lineIndex] : null
        readonly property bool seekable: root.playerAvailable && !!root.lyrics?.canSeekLines
            && root.lyrics.player === root.activePlayer && !root.lyrics.settling
            && Number.isFinite(cue?.t) && cue.t >= 0 && !!cue.x?.trim()

        function playFromLine() {
            if (!seekable)
                return;
            const player = root.activePlayer;
            if (!root.lyrics.seekToLine(lineIndex))
                return;
            played();
            if (!player.isPlaying && player.canPlay)
                player.play();
        }

        spacing: Theme.spacingXXS
        Accessible.role: seekable ? Accessible.Button : Accessible.StaticText
        Accessible.name: translation ? translation + "\n" + originalText : primary.text
        Accessible.onPressAction: playFromLine()

        StyledText {
            id: primary
            width: line.width
            text: line.translation || line.originalText
            color: line.lineStyle.color
            font.family: line.lineStyle.family || resolvedFontFamily
            font.pixelSize: line.lineStyle.size
            font.weight: line.lineStyle.weight
            font.underline: line.seekable && hover.hovered
            horizontalAlignment: root.lyricAlignment
            wrapMode: Text.Wrap
            Accessible.ignored: true
        }

        StyledText {
            width: line.width
            text: line.translation ? line.originalText : ""
            visible: text.length > 0
            color: line.lineStyle.secondaryColor
            font.family: primary.font.family
            font.pixelSize: line.lineStyle.secondarySize
            font.underline: primary.font.underline
            horizontalAlignment: root.lyricAlignment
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
                    pressedPlayer = root.activePlayer;
                    pressedCue = line.cue;
                    wasHighlighted = line.highlighted;
                }
            }
            onTapped: {
                if (pressedPlayer === root.activePlayer && pressedCue === line.cue && (!wasHighlighted || line.highlighted))
                    line.playFromLine();
            }
        }
    }

    // Both pill orientations share one monitor of DMS's default output.
    PwNodePeakMonitor {
        id: outputMonitor
        enabled: root.showVisualizer && root.shouldDisplay && root.playing && root.surfaceLive
            && root.visible && (root.Window.window?.visible ?? false) && AudioService.pipewireReady && !!AudioService.sink
        node: enabled ? AudioService.sink : null

        // A limited channel can stay near full scale while the other still moves.
        readonly property real inputLevel: {
            let total = 0;
            for (const value of peaks)
                total += value;
            return peaks.length ? total / peaks.length : 0;
        }
        property real pendingPeak: 0
        property real pendingSum: 0
        property int pendingCount: 0
        // Keep the same 270 ms response when reduced motion changes the tick rate.
        readonly property real smoothing: 1 - Math.exp(-sampleTimer.interval / 270)
        property real average: 0
        property real deviation: 0
        property var samples: []
        readonly property int capacity: 48

        onNodeChanged: reset()
        onInputLevelChanged: {
            pendingPeak = Math.max(pendingPeak, inputLevel);
            pendingSum += inputLevel;
            ++pendingCount;
        }

        function clearPending() {
            pendingPeak = 0;
            pendingSum = 0;
            pendingCount = 0;
        }

        function reset() {
            clearPending();
            average = 0;
            deviation = 0;
            samples = [];
        }

        function barLevel(input) {
            // PwNodePeakMonitor reports cube-root peaks. Track local dynamics before
            // clamping so even small changes around full scale stay visible.
            if (!average)
                average = input;
            const delta = input - average;
            average += smoothing * delta;
            deviation += smoothing * (Math.abs(delta) - deviation);

            // Reserve headroom for beats, limit the gain on tiny fluctuations
            // and fade out quiet input instead of magnifying the noise floor.
            const accent = Math.tanh(delta / Math.max(0.01, 1.8 * deviation));
            const strength = Math.min(1, input);
            return strength * (2 - strength) * (0.54 + 0.42 * accent);
        }

        function sample() {
            // Keep brief hits without letting a single peak fill the entire tick.
            const input = pendingCount ? 0.75 * pendingSum / pendingCount + 0.25 * pendingPeak : inputLevel;
            clearPending();
            if (input === 0 && !samples.some(value => value > 0)) {
                reset();
                return;
            }
            samples = [barLevel(input)].concat(samples.slice(0, capacity - 1));
        }
    }

    onActivePlayerChanged: outputMonitor.reset()
    onTrackTitleChanged: outputMonitor.reset()

    Timer {
        id: sampleTimer
        interval: Theme.reduceMotion ? 140 : 60
        running: outputMonitor.enabled && (outputMonitor.samples.length > 0 || outputMonitor.pendingPeak > 0 || outputMonitor.inputLevel > 0)
        repeat: true
        onTriggered: outputMonitor.sample()
    }

    component Waveform: Item {
        id: waveform
        required property bool background
        readonly property int barCount: background ? Math.max(6, Math.min(outputMonitor.capacity, Math.round(width / 6))) : 6
        readonly property real pitch: width / barCount

        opacity: background ? 0.20 : 1
        Accessible.ignored: true

        Repeater {
            model: waveform.barCount
            delegate: Rectangle {
                required property int index
                readonly property real level: outputMonitor.samples[waveform.barCount - 1 - index] ?? 0

                x: (index + 0.5) * waveform.pitch - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: waveform.pitch * 0.68
                height: Math.min(waveform.height, Math.max(waveform.background ? 0 : 2, Math.round(level * waveform.height)))
                radius: width / 2
                color: Theme.primary

                Behavior on height {
                    enabled: !Theme.reduceMotion
                    NumberAnimation { duration: 50; easing.type: Easing.OutQuad }
                }
            }
        }
    }

    component BarLyric: Item {
        id: block
        property bool stacked: false
        readonly property bool trailing: root.visualizerPosition === "right"
        readonly property bool backdrop: root.visualizerPosition === "background"
        readonly property real extra: visualizer.active && !backdrop
            ? (stacked ? visualizer.height + Theme.spacingXXS : visualizer.width + Theme.spacingXS) : 0

        // VerticalFit leaves implicitWidth at the requested font size.
        readonly property real textWidth: label.customFont && !stacked ? Math.min(label.contentWidth, label.width) : label.width
        implicitWidth: stacked ? label.implicitWidth : textWidth + extra
        implicitHeight: label.height + (stacked ? extra : 0)
        width: stacked ? label.width : implicitWidth

        StyledText {
            id: label
            readonly property bool customFont: root.barStyle.customSize || !!root.barStyle.family
            x: !block.stacked && !block.trailing ? block.extra : 0
            y: block.stacked && !block.trailing ? block.extra : 0
            width: block.stacked ? Math.min(root.maxTextWidth, customFont ? root.widgetThickness : 128)
                : Math.min(implicitWidth, root.maxTextWidth)
            height: customFont && !block.stacked ? Math.min(implicitHeight, root.widgetThickness) : implicitHeight
            text: root.displayText
            color: root.barStyle.color
            font.family: root.barStyle.family || resolvedFontFamily
            font.pixelSize: customFont && block.stacked
                ? Math.min(root.barStyle.size, Math.max(minimumPixelSize, Math.floor(width))) : root.barStyle.size
            font.weight: root.barStyle.weight
            fontSizeMode: customFont && !block.stacked ? Text.VerticalFit : Text.FixedSize
            minimumPixelSize: root.barStyle.minimumSize
            horizontalAlignment: block.stacked ? Text.AlignHCenter : Text.AlignLeft
            elide: Text.ElideRight
            wrapMode: block.stacked ? Text.Wrap : Text.NoWrap
            maximumLineCount: block.stacked ? 2 : 1
        }

        Loader {
            id: visualizer
            active: block.visible && !!outputMonitor.node
            z: -1
            width: block.stacked ? Math.min(label.width, Math.max(0, root.widgetThickness - 4))
                : block.backdrop ? block.textWidth : Math.max(18, Math.round(root.effectiveIconSize * 1.25))
            height: block.stacked ? (block.backdrop ? label.height : label.font.pixelSize + 2)
                : Math.min(label.height, Math.max(0, root.widgetThickness - 4))
            x: block.stacked ? (block.width - width) / 2 : block.trailing ? block.width - width : 0
            y: !block.stacked ? (block.height - height) / 2 : block.trailing ? block.height - height : 0
            sourceComponent: Waveform {
                background: block.backdrop
            }
        }
    }

    horizontalBarPill: Component {
        Item {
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

                BarLyric {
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

                BarLyric {
                    id: verticalText
                    stacked: true
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }

    pillRightClickAction: () => root.toggleWithMode("settings")

    function toggleWithMode(mode) {
        if (mode !== "settings") {
            root.triggerPopout();
            return;
        }
        root.surfaceContext?.ensureVisible(root);
        const anchor = root.pillAnchor();
        if (!anchor)
            return;
        settingsPopout.setTriggerPosition(anchor.trigger.x, anchor.trigger.y, anchor.trigger.width,
            anchor.section, anchor.screen, anchor.position, anchor.thickness, anchor.spacing, anchor.config, root);
        PopoutManager.requestPopout(settingsPopout, undefined, root.popoutTriggerId);
    }

    PluginPopout {
        id: settingsPopout

        pluginId: root.pluginId
        contentWidth: root.popoutWidth
        pluginContent: Component {
            PopoutComponent {
                headerText: "歌词设置"
                spacing: Theme.spacingS
                headerActions: Component {
                    DActionButton {
                        iconName: "close"
                        tooltipText: "关闭设置"
                        Accessible.name: tooltipText
                        buttonSize: 36
                        onClicked: settingsPopout.close()
                    }
                }

                DFlickable {
                    id: settingsView
                    x: Theme.spacingS
                    width: parent.width - 2 * Theme.spacingS
                    height: Math.min(contentHeight, 520, (settingsPopout.screen?.height ?? 800) * 0.65)
                    contentWidth: width
                    contentHeight: settings.implicitHeight
                    clip: true

                    Loader {
                        id: settings
                        width: settingsView.width - Theme.spacingS
                        // Use the same revision as DMS's settings page after a plugin reload.
                        source: {
                            const url = Qt.resolvedUrl("LyricsStatusSettings.qml").toString();
                            return root.pluginService?.pluginComponentUrl?.(root.pluginId, url) ?? url;
                        }
                        onLoaded: attachSettings(item)
                        function attachSettings(page) {
                            page.compact = true;
                            page.defaultBarTextSize = Qt.binding(() => root.textSize);
                            page.transientSurfaceTracker = settingsPopout.transientSurfaceTracker;
                            // Let the sliders finish initializing before they can write settings.
                            page.pluginService = Qt.binding(() => root.pluginService);
                        }
                    }
                }
            }
        }
    }

    popoutWidth: 420
    popoutContent: Component {
        Item {
            id: popoutSurface

            property var parentPopout: null
            readonly property bool showing: visible && (parentPopout?.shouldBeVisible ?? true)
            // Keep the text rectangle inside the cover's rounded corners, even at the end of the list.
            readonly property real contentInset: Math.max(Theme.spacingM, Math.ceil(Math.min(Theme.windowRadius, width / 2) / 3))
            implicitHeight: popoutColumn.implicitHeight + 2 * contentInset

            Widgets.MediaArtBackdrop {
                id: backdrop
                anchors.fill: parent
                activePlayer: root.activePlayer
                artUrl: root.playerAvailable && TrackArtService.artReadyFor(root.activePlayer) ? TrackArtService.resolvedArtUrl : ""
                radius: Theme.windowRadius
            }

            Column {
                id: popoutColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: popoutSurface.contentInset
                clip: true

                Item {
                    width: parent.width
                    height: 40

                    Widgets.MediaArtwork {
                        id: albumArt
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spacingS
                        width: parent.height
                        height: width
                        cornerRadius: width / 2
                        artUrl: backdrop.artUrl
                        Accessible.ignored: true

                        NumberAnimation on rotation {
                            from: 0
                            to: 360
                            duration: 16000
                            loops: Animation.Infinite
                            running: albumArt.hasRenderedImage && albumArt.artUrl !== "" && !Theme.reduceMotion
                            paused: running && (!root.playing || !popoutSurface.showing || !albumArt.Window.window?.visible)
                            onStopped: albumArt.rotation = 0
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.spacingXS

                        DActionButton {
                            visible: transcript.browsing && transcript.activeLine >= 0
                            iconName: "my_location"
                            tooltipText: "回到当前歌词"
                            Accessible.name: tooltipText
                            buttonSize: 36
                            onClicked: transcript.resumeFollowing()
                        }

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

                StyledText {
                    width: parent.width
                    leftPadding: Theme.spacingS
                    bottomPadding: Theme.spacingS
                    text: root.trackArtist ? root.trackTitle + " · " + root.trackArtist : root.trackTitle
                    visible: text.length > 0
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.surfaceVariantText
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    width: parent.width
                    visible: transcript.count === 0
                    text: root.lyrics?.state === "error" ? "Lyrics provider unavailable"
                        : root.lyrics?.state === "none" ? "No lyrics found" : root.statusLine || "No lyrics"
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeMedium
                    horizontalAlignment: root.lyricAlignment
                    wrapMode: Text.Wrap
                }

                ListView {
                    id: transcript
                    width: parent.width
                    height: Math.min(contentHeight, 360)
                    clip: true
                    spacing: root.translateLyrics ? Theme.spacingM : Theme.spacingS
                    model: root.lyricLines || []
                    // Leave space to center even the first and last cues. Short songs fit without scrolling.
                    topMargin: root.lyrics?.synced && contentHeight > height ? height / 2 : 0
                    bottomMargin: topMargin
                    currentIndex: -1
                    cacheBuffer: 0
                    boundsBehavior: Flickable.StopAtBounds

                    readonly property bool showing: visible && popoutSurface.showing
                    readonly property int activeLine: root.lyrics?.synced ? root.lyrics.activeIndex ?? -1 : -1
                    property bool browsing: false
                    property bool positioned: false

                    function resumeFollowing() {
                        browsing = false;
                        resumeTimer.stop();
                        cancelFlick();
                        Qt.callLater(followCurrent);
                    }

                    function resetFollowing() {
                        scroll.stop();
                        positioned = false;
                        resumeFollowing();
                    }

                    function followCurrent() {
                        if (!showing || browsing || moving || hold.pressed || !count || height <= 0 || !root.lyrics?.synced)
                            return;
                        const index = Math.max(0, activeLine);
                        if (index >= count)
                            return;
                        forceLayout();
                        // Let ListView instantiate distant rows before using their actual wrapped heights.
                        const jump = !positioned || !itemAtIndex(index);
                        if (jump) {
                            scroll.stop();
                            positioned = true;
                            positionViewAtIndex(index, ListView.Center);
                            forceLayout();
                        }
                        const row = itemAtIndex(index);
                        if (!row)
                            return;
                        // Align an exceptionally tall row at its beginning so the first words stay readable.
                        const target = topMargin > 0 ? Math.round(row.y - Math.max(0, (height - row.height) / 2)) : originY;
                        if (scroll.running && scroll.to === target)
                            return;
                        scroll.stop();
                        if (jump || Theme.reduceMotion || Math.abs(contentY - target) < 1) {
                            contentY = target;
                        } else {
                            scroll.to = target;
                            scroll.start();
                        }
                    }

                    onModelChanged: resetFollowing()
                    onShowingChanged: resetFollowing()
                    onActiveLineChanged: Qt.callLater(followCurrent)
                    onTopMarginChanged: Qt.callLater(followCurrent)
                    onHeightChanged: Qt.callLater(followCurrent)
                    onWidthChanged: Qt.callLater(followCurrent)
                    onMovementStarted: {
                        scroll.stop();
                        resumeTimer.stop();
                        browsing = !!root.lyrics?.synced;
                    }
                    onMovementEnded: {
                        if (browsing && !hold.pressed)
                            resumeTimer.restart();
                    }

                    // Keep the line under the pointer still while the user decides whether to tap or drag.
                    TapHandler {
                        id: hold
                        gesturePolicy: TapHandler.DragThreshold
                        onPressedChanged: {
                            if (pressed) {
                                scroll.stop();
                                resumeTimer.stop();
                            } else if (transcript.browsing && !transcript.moving) {
                                resumeTimer.restart();
                            } else {
                                Qt.callLater(transcript.followCurrent);
                            }
                        }
                    }

                    Timer {
                        id: resumeTimer
                        interval: 3500
                        onTriggered: transcript.resumeFollowing()
                    }

                    NumberAnimation {
                        id: scroll
                        target: transcript
                        property: "contentY"
                        duration: 320
                        easing.type: Easing.OutCubic
                    }

                    delegate: LyricText {
                        required property var modelData
                        required property int index
                        lineIndex: index
                        activeLine: transcript.activeLine
                        width: transcript.width
                        originalText: root.originalLineText(modelData, root.lyrics?.synced)
                        onPlayed: transcript.resumeFollowing()
                        // Translation arrival and wrapping can move the active row without changing its index.
                        onYChanged: if (highlighted) Qt.callLater(transcript.followCurrent)
                        onHeightChanged: if (highlighted) Qt.callLater(transcript.followCurrent)
                    }
                }
            }
        }
    }
}
