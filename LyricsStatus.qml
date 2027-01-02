pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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
    readonly property var barAnimations: ["roll", "rollDown", "slide", "slideRight", "fade", "zoom"]
    readonly property string barLyricEffect: {
        const effect = pluginData.barLyricEffect;
        return barAnimations.includes(effect) || effect === "random" || effect === "none" ? effect : "roll";
    }
    readonly property bool scrollLongLyrics: (pluginData.scrollLongLyrics ?? true) === true
    readonly property bool karaoke: (pluginData.karaoke ?? true) === true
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
    readonly property real seekDuration: activePlayer?.positionSupported && activePlayer.lengthSupported
        && Number.isFinite(activePlayer.length) && activePlayer.length > 0 ? activePlayer.length : 0
    readonly property var lrcLines: lyrics?.synced ? null : parseLrc(lyrics?.plainLines)
    readonly property bool timedLyrics: !!lyrics?.synced || !!lrcLines
    readonly property var lyricLines: lyrics?.synced ? lyrics.lines : lrcLines ?? lyrics?.plainLines
    readonly property int activeLine: lyricClock.index
    readonly property bool canSeekLines: lyrics?.synced
        ? playerAvailable && lyrics.player === activePlayer && !lyrics.settling && !!lyrics.canSeekLines
        : !!lyricClock.lines && !!activePlayer?.canSeek && seekDuration > 0
    readonly property string originalLyric: {
        if (!lyrics || !Array.isArray(lyricLines))
            return "";
        if (timedLyrics)
            return originalLineText(lyricLines[activeLine], true);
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

    // DMS passes embedded xesam:asText through as plainLines, even for LRC.
    // Leave the shared controller untouched and keep mixed or invalid text intact.
    function parseLrc(lines) {
        if (!Array.isArray(lines) || !lines.length)
            return null;
        const stamp = /^\[(\d{1,3}):([0-5]\d)(?:\.(\d{1,3}))?\]\s*/;
        const cues = [];
        let offset = 0;
        for (const raw of lines) {
            if (typeof raw !== "string")
                return null;
            let text = raw.trim();
            if (!text || /^\[(?:ar|ti|al|au|by|re|ve|length):.*\]$/i.test(text))
                continue;
            const shift = /^\[offset:\s*([+-]?\d{1,8})\]$/i.exec(text);
            if (shift) {
                offset = Number(shift[1]);
                continue;
            }
            const times = [];
            let match = stamp.exec(text);
            if (!match)
                return null;
            while (match) {
                const ms = Number((match[3] ?? "").padEnd(3, "0"));
                times.push((Number(match[1]) * 60 + Number(match[2])) * 1000 + ms);
                text = text.slice(match[0].length);
                match = stamp.exec(text);
            }
            for (const t of times)
                cues.push({t, x: text, repeatOffset: t - times[0]});
        }
        if (!cues.some(cue => cue.x))
            return null;
        // A positive LRC offset advances the lyrics. Group simultaneous lines as DMS does.
        const result = [];
        for (const raw of cues.sort((a, b) => a.t - b.t)) {
            const cue = lrcCue(raw, offset);
            const last = result[result.length - 1];
            if (last?.t === cue.t) {
                last.x = [last.x, cue.x].filter(Boolean).join("\n");
                // Simultaneous lines share one display row, not one sequence of words.
                delete last.w;
                delete last.e;
            } else {
                result.push(cue);
            }
        }
        return result;
    }

    // Enhanced LRC puts absolute word starts inside a line. A final marker
    // without text ends the last word; repeated line stamps shift all markers.
    function lrcCue(raw, offset) {
        const cue = {t: Math.max(0, raw.t - offset) / 1000, x: raw.x};
        const marker = /<(\d{1,3}):([0-5]\d)(?:\.(\d{1,3}))?>/g;
        const words = [];
        let start = cue.t, cursor = 0, match;
        while ((match = marker.exec(raw.x)) !== null) {
            const ms = (Number(match[1]) * 60 + Number(match[2])) * 1000 + Number((match[3] ?? "").padEnd(3, "0"));
            const at = Math.max(0, ms + raw.repeatOffset - offset) / 1000;
            if (match.index > cursor)
                words.push({t: start, e: at, x: raw.x.slice(cursor, match.index)});
            start = at;
            cursor = marker.lastIndex;
        }
        if (cursor) {
            if (cursor < raw.x.length)
                words.push({t: start, x: raw.x.slice(cursor)});
            else
                cue.e = start;
            cue.x = words.map(word => word.x).join("");
            cue.w = words;
        }
        return cue;
    }

    // Both kinds of timed lyrics and the seek bar use the same player clock.
    // Quickshell's position is extrapolated and can miss a seek indefinitely.
    Timer {
        id: lyricClock
        readonly property var player: root.activePlayer?.positionSupported ? root.activePlayer : null
        readonly property var lines: player && root.timedLyrics && subscription.active && root.lyrics?.player === player
            && !root.lyrics.pending && !root.lyrics.settling && !root.lyrics.refreshPending ? root.lyricLines : null
        readonly property real speed: playbackRate()
        readonly property string busName: player && (lines || progressUsers) && DMSService.isConnected
            && !MprisController.isIdle(player) ? player.dbusName : ""
        property int progressUsers: 0
        property real position: 0
        property int index: -1
        property real anchor: 0
        property real anchorWall: 0
        property real anchorRate: 0
        property int revision: 0
        property real readStarted: 0
        property real lastSample: -1
        property bool confirmed: false

        function currentTime() {
            return anchor + Math.max(0, Date.now() - anchorWall) * anchorRate / 1000;
        }

        // The speed binding can still describe the old player during a source switch.
        function playbackRate() {
            return player?.isPlaying ? player.rate ?? 1 : 0;
        }

        function setPosition(at, rate = playbackRate()) {
            anchor = Number.isFinite(at) && at >= 0 ? at : 0;
            anchorWall = Date.now();
            anchorRate = Number.isFinite(rate) && rate > 0 ? rate : 0;
            update(anchor);
        }

        function update(at = currentTime()) {
            stop();
            position = at;
            // Upper bound: a cue becomes current at its exact timestamp.
            let lo = 0, hi = lines?.length ?? 0;
            while (lo < hi) {
                const mid = (lo + hi) >> 1;
                if (lines[mid].t <= position)
                    lo = mid + 1;
                else
                    hi = mid;
            }
            index = lo - 1;
            sweep.position = at;
            if (!player || !anchorRate)
                return;
            // The sweep samples this same anchor without waking the seek bar or searching for lines.
            const next = lines?.[lo]?.t ?? Infinity;
            const delay = Math.min(progressUsers ? 80 : Infinity, (next - position) * 1000 / anchorRate);
            if (Number.isFinite(delay)) {
                interval = Math.max(1, Math.min(2147483647, Math.ceil(delay)));
                start();
            }
        }

        function invalidateReads() {
            ++revision;
            readStarted = 0;
            lastSample = -1;
            confirmed = false;
        }

        function reset(at, readNow = true) {
            invalidateReads();
            setPosition(at);
            if (readNow)
                Qt.callLater(checkPosition);
        }

        // DMSService only transports this Properties.Get to the selected player's
        // session bus name. The result is MPRIS Position in microseconds.
        function checkPosition() {
            if (!busName || (readStarted && Date.now() - readStarted < 1500))
                return;
            const token = ++revision;
            readStarted = Date.now();
            DMSService.dbusGetProperty("session", busName, "/org/mpris/MediaPlayer2",
                "org.mpris.MediaPlayer2.Player", "Position", response => {
                    if (!lyricClock || token !== revision || !busName)
                        return;
                    const elapsed = Date.now() - readStarted;
                    readStarted = 0;
                    if (response?.error || response?.result?.value == null || elapsed < 0 || elapsed > 1000)
                        return;
                    const at = Number(response.result.value) / 1e6;
                    if (!Number.isFinite(at) || at < 0 || (root.seekDuration > 0 && at > root.seekDuration))
                        return;
                    applySample(at);
                });
        }

        function applySample(at) {
            const previous = lastSample;
            lastSample = at;
            // A first read after a track change can still describe the old track.
            // Once established, follow silent seeks even when buffering at the target.
            if (!confirmed && speed > 0 && Math.abs(at - currentTime()) > 1
                    && (previous < 0 || at <= previous || at - previous > speed + 0.5))
                return;
            confirmed = true;
            setPosition(at, at === previous ? 0 : speed);
        }

        onPlayerChanged: reset(player?.position ?? 0)
        onBusNameChanged: {
            invalidateReads();
            Qt.callLater(checkPosition);
        }
        onLinesChanged: {
            invalidateReads();
            update();
            Qt.callLater(checkPosition);
        }
        onProgressUsersChanged: update()
        onSpeedChanged: reset(currentTime())
        onTriggered: update()
    }

    Connections {
        target: lyricClock.player
        function onPositionChanged() {
            // DMS also emits synthetic position ticks, sometimes once per animation frame.
            if (!MprisController.refreshingPosition)
                lyricClock.reset(lyricClock.player.position, false);
        }
        function onTrackChanged() { lyricClock.reset(0); }
    }

    // Some players never emit Seeked, including while paused.
    Timer {
        objectName: "lyricPositionCheck"
        interval: root.playing ? 300 : 1200
        repeat: true
        running: !!lyricClock.busName
        onTriggered: lyricClock.checkPosition()
    }

    // Only the current cue needs frame updates. Seeks, pauses and corrections
    // set position directly in lyricClock.update(), even with the popout closed.
    FrameAnimation {
        id: sweep
        property real position: 0
        property int users: 0
        readonly property var cue: root.karaoke && !Theme.reduceMotion && root.timedLyrics && root.originalLyric
            ? lyricClock.lines?.[root.activeLine] : null
        readonly property real end: {
            if (!cue)
                return 0;
            const next = lyricClock.lines?.[root.activeLine + 1]?.t;
            const until = Number.isFinite(next) && next > cue.t ? next : root.seekDuration;
            return Number.isFinite(cue.e) && cue.e > cue.t
                ? (until > cue.t ? Math.min(cue.e, until) : cue.e) : until;
        }
        readonly property bool available: !!cue && end > cue.t
        running: users > 0 && available && lyricClock.anchorRate > 0 && position < (spans[spans.length - 1]?.e ?? end)
        onTriggered: position = lyricClock.currentTime()

        // DMS groups voices into parts. Only use a word sequence if it describes
        // the displayed line in reading order; otherwise sweep the whole cue.
        readonly property var spans: {
            if (!available || !cue)
                return [];
            const words = cue.parts?.length === 1 ? cue.parts[0].w : cue.w;
            if (!Array.isArray(words) || !words.length)
                return [];
            const result = [];
            let text = "";
            for (const word of words) {
                if (!Number.isFinite(word?.t) || word.t < cue.t || word.t >= end || typeof word.x !== "string")
                    return [];
                const last = result[result.length - 1];
                if (last && word.t < last.t)
                    return [];
                text += word.x;
                const width = wordMetrics.advanceWidth(text.trim());
                const stop = word.e > word.t && Number.isFinite(word.e) ? Math.min(word.e, end) : end;
                if (last && last.t === word.t) {
                    last.width = width;
                    last.e = stop;
                } else {
                    if (last)
                        last.e = Math.min(last.e, word.t);
                    result.push({t: word.t, e: stop, width});
                }
            }
            return text.trim() === root.originalLyric ? result : [];
        }
        readonly property real progress: {
            if (!available || position <= cue.t)
                return 0;
            if (position >= end)
                return 1;
            const width = spans[spans.length - 1]?.width;
            if (!width)
                return (position - cue.t) / (end - cue.t);
            let before = 0;
            for (const span of spans) {
                if (position <= span.t)
                    break;
                if (position < span.e)
                    return (before + (span.width - before) * (position - span.t) / (span.e - span.t)) / width;
                before = span.width;
            }
            return before / width;
        }
    }

    FontMetrics {
        id: wordMetrics
        font.family: root.currentStyle.family || Qt.application.font.family
        font.pixelSize: root.currentStyle.size
        font.weight: root.currentStyle.weight
    }

    // Leave time to read a short cue before the next transition, including at faster playback rates.
    function cueDurationMs(index) {
        const seconds = lyricLines?.[index + 1]?.t - lyricLines?.[index]?.t;
        return seconds > 0 ? seconds * 1000 / (lyricClock.speed > 0 ? lyricClock.speed : 1) : Infinity;
    }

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
            const text = originalLineText(line, timedLyrics);
            if (hasForeignText(text))
                translationQueue.add(text);
        }
        translateNext();
    }

    function translateNext() {
        if (!translationLines || activeTranslation || !translationQueue.size)
            return;
        const current = timedLyrics ? originalLineText(translationLines[activeLine], true) : "";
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

    // Clip a second rendering of the same text, never a substring: glyphs,
    // kerning, wrapping, fitted fonts and ellipses stay in exactly the same place.
    component LyricInk: StyledText {
        required property Text original
        width: original.width
        height: original.height
        text: original.text
        font: original.font
        fontSizeMode: original.fontSizeMode
        minimumPixelSize: original.minimumPixelSize
        horizontalAlignment: original.horizontalAlignment
        wrapMode: original.wrapMode
        elide: original.elide
        maximumLineCount: original.maximumLineCount
        Accessible.ignored: true
    }

    component KaraokeText: StyledText {
        id: base
        required property bool isCurrent
        required property color normalColor
        property color pendingColor: normalColor
        property color sungColor: normalColor
        readonly property bool sweeping: isCurrent && visible && !!text && sweep.available
        color: sweeping ? Qt.alpha(pendingColor, Math.min(pendingColor.a, sungColor.a) * 0.62) : normalColor

        Loader {
            active: base.sweeping
            sourceComponent: Item {
                id: ink
                Component.onCompleted: ++sweep.users
                Component.onDestruction: --sweep.users
                // Qt supplies the actual visual rows, including the short last
                // row. Accumulate widths once per layout, not once per frame.
                property var rows: []
                readonly property var lastRow: base.lineCount > 1 ? rows[rows.length - 1] : null
                readonly property real distance: sweep.progress * (lastRow?.end ?? base.contentWidth)
                readonly property var currentLine: lastRow ? rows.find(r => r.end > distance) ?? lastRow : null
                readonly property real rowWidth: currentLine?.width ?? base.contentWidth
                readonly property real rowLeft: base.effectiveHorizontalAlignment === Text.AlignRight ? base.width - rowWidth
                    : base.effectiveHorizontalAlignment === Text.AlignHCenter ? (base.width - rowWidth) / 2 : 0

                // Connecting lineLaidOut changes Qt's baseline rounding. Keep
                // that signal off both visible copies to avoid double outlines.
                LyricInk {
                    original: base
                    visible: false
                    text: base.lineCount > 1 ? base.text : ""
                    onLineLaidOut: line => {
                        if (line.number === 0)
                            ink.rows.length = 0;
                        const start = ink.rows[line.number - 1]?.end ?? 0;
                        ink.rows[line.number] = {y: line.y, height: line.height, width: line.implicitWidth,
                            start, end: start + line.implicitWidth};
                        if (line.isLast || line.number + 1 === maximumLineCount)
                            ink.rowsChanged();
                    }
                }

                // Two clips suffice even for a very long wrapped cue.
                Item {
                    width: base.width
                    height: currentRow.y
                    visible: height > 0
                    clip: true
                    LyricInk {
                        original: base
                        color: base.sungColor
                        text: base.lineCount > 1 ? base.text : ""
                    }
                }

                Item {
                    id: currentRow
                    objectName: "karaokeFill"
                    y: ink.currentLine?.y ?? 0
                    height: ink.currentLine?.height ?? base.height
                    width: Math.max(0, ink.rowLeft + ink.distance - (ink.currentLine?.start ?? 0))
                    clip: true
                    LyricInk {
                        original: base
                        y: -currentRow.y
                        color: base.sungColor
                    }
                }
            }
        }
    }

    component LyricText: Rectangle {
        id: line

        required property int lineIndex
        required property int activeLine
        required property string originalText
        signal played()
        readonly property string translation: root.translationFor(originalText)
        readonly property bool highlighted: lineIndex === activeLine
        readonly property LyricStyle lineStyle: highlighted ? root.currentStyle
            : lineIndex < activeLine ? root.playedStyle : root.upcomingStyle
        readonly property var cue: root.timedLyrics ? root.lyricLines?.[lineIndex] : null
        readonly property bool seekable: root.canSeekLines && Number.isFinite(cue?.t) && cue.t >= 0 && !!cue.x?.trim()
        readonly property bool hovered: seekable && hover.hovered

        function playFromLine() {
            if (!seekable)
                return;
            const player = root.activePlayer;
            const duration = root.lyrics.synced ? root.lyrics.duration : root.seekDuration;
            const target = Math.max(0.1, Math.min(cue.t, duration * 0.99));
            if (root.lyrics.synced) {
                if (!root.lyrics.seekToLine(lineIndex))
                    return;
            } else {
                player.position = target;
            }
            lyricClock.reset(target, false);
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
            isCurrent: line.highlighted
            normalColor: line.lineStyle.color
            pendingColor: root.upcomingStyle.color
            font.family: line.lineStyle.family || resolvedFontFamily
            font.pixelSize: line.lineStyle.size
            font.weight: line.lineStyle.weight
            horizontalAlignment: root.lyricAlignment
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
            isCurrent: line.highlighted
            normalColor: line.lineStyle.secondaryColor
            pendingColor: root.upcomingStyle.secondaryColor
            sungColor: line.lineStyle.color
            font.family: primary.font.family
            font.pixelSize: line.lineStyle.secondarySize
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

    // Match the active MPRIS player to a PipeWire stream for both the popout
    // and the bar, and follow its actual links as they change.
    PwObjectTracker {
        id: playerAudio
        property int popouts: 0
        readonly property bool visualize: root.showVisualizer && root.shouldDisplay && root.playing
            && root.surfaceLive && root.visible && (root.Window.window?.visible ?? false)
        readonly property var player: (popouts || visualize) && AudioService.pipewireReady ? root.activePlayer : null
        readonly property var ownerQuery: player?.dbusName && DMSService.isConnected
            ? {name: player.dbusName} : null
        property int pid: 0

        onOwnerQueryChanged: {
            const query = ownerQuery;
            pid = query ? -1 : 0;
            if (!query)
                return;
            DMSService.dbusCall("session", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                "org.freedesktop.DBus", "GetConnectionUnixProcessID", [query.name], response => {
                    if (!playerAudio || query !== ownerQuery)
                        return;
                    const value = response?.result?.values?.[0];
                    pid = Number.isInteger(value) && value > 0 ? value : 0;
                });
        }

        function appKey(value) {
            return String(value || "").toLowerCase().replace(/\.desktop$/, "").replace(/[\s_-]/g, "");
        }

        function matchesApp(node, candidate) {
            const props = node.properties;
            const keys = [candidate.identity, candidate.desktopEntry, candidate.dbusName?.split(".")[3]].map(appKey).filter(Boolean);
            return [props["application.id"], props["application.process.binary"], props["application.name"], node.name]
                .some(value => value && keys.includes(appKey(value)));
        }

        readonly property var candidates: {
            if (!player || pid < 0)
                return [];
            const streams = Pipewire.nodes.values.filter(node => node?.audio && node.isStream && node.isSink
                && !["Notification", "Event", "System"].includes(node.properties["media.role"]));
            const owned = streams.filter(node => pid > 0 && Number(node.properties["application.process.id"]) === pid);
            if (owned.length)
                return owned;
            // Native PipeWire clients may only publish a PID on the client,
            // and browsers often play through a separate audio process.
            return streams.filter(node => matchesApp(node, player) && !MprisController.availablePlayers.some(
                other => other && other !== player && matchesApp(node, other)));
        }
        readonly property var links: candidates.length ? Pipewire.links.values.filter(link =>
            candidates.includes(link?.source) && link.target?.audio && link.target.isSink && !link.target.isStream) : []
        objects: links

        readonly property var stream: {
            if (candidates.length <= 1)
                return candidates[0] ?? null;
            const named = candidates.filter(node => root.trackTitle && node.properties["media.name"] === root.trackTitle);
            if (named.length === 1)
                return named[0];
            const live = candidates.filter(node => links.some(link => link.source === node && link.state === PwLinkState.Active));
            return root.playing && live.length === 1 ? live[0] : null;
        }
        readonly property var sink: {
            if (!stream)
                return null;
            const outputs = links.filter(link => link.source === stream && link.state !== PwLinkState.Error);
            // Stereo links share a target. Don't guess during a split route.
            const target = outputs[0]?.target ?? null;
            return outputs.every(link => link.target === target) ? target : null;
        }
    }

    // Tap the selected player's stream before it mixes with other applications.
    PwNodePeakMonitor {
        id: outputMonitor
        enabled: playerAudio.visualize && !!playerAudio.stream
        node: enabled ? playerAudio.stream : null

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

    // Pick once for all visible pills, and keep both frames on the same effect throughout the transition.
    property string transitionEffect: ""
    property int transitionLine: -1
    // Returning to a cue after a seek should make a fresh choice.
    onActiveLineChanged: if (transitionLine !== activeLine) transitionLine = -1

    function chooseBarTransition() {
        if (transitionLine === activeLine)
            return;
        transitionLine = activeLine;
        if (barLyricEffect === "random") {
            const choices = barAnimations.filter(effect => effect !== transitionEffect);
            transitionEffect = choices[Math.floor(Math.random() * choices.length)];
        } else {
            transitionEffect = barLyricEffect;
        }
    }

    component BarFrame: Item {
        id: frame
        required property bool stacked
        required property bool scrollable
        required property real phase
        property bool outgoing: false
        property alias text: label.text
        property real offset: 0
        readonly property real overflow: scrollable ? Math.max(0, label.contentWidth - width) : 0

        // VerticalFit leaves implicitWidth at the requested font size.
        implicitWidth: label.customFont && !stacked ? Math.min(label.contentWidth, label.width) : label.implicitWidth
        implicitHeight: label.height
        width: stacked ? label.width : Math.min(implicitWidth, root.maxTextWidth)
        clip: overflow > 0
        transformOrigin: stacked ? Item.Center : Item.Left
        scale: root.transitionEffect === "zoom" ? 1 - phase * 0.14 : 1
        opacity: root.transitionEffect === "fade" || root.transitionEffect === "zoom"
            ? Math.max(0, 1 - Math.abs(phase) * 1.6) : 1 - Math.abs(phase) * 0.6

        KaraokeText {
            id: label
            readonly property bool customFont: root.barStyle.customSize || !!root.barStyle.family
            x: -Theme.snap(Math.min(frame.offset, frame.overflow), Window.window?.devicePixelRatio)
            width: frame.stacked ? Math.min(root.maxTextWidth, customFont ? root.widgetThickness : 128)
                : Math.min(implicitWidth, root.maxTextWidth)
            height: customFont && !frame.stacked ? Math.min(implicitHeight, root.widgetThickness) : implicitHeight
            isCurrent: !frame.outgoing && root.surfaceLive && !!Window.window?.visible
            // Keep the completed line lit as it leaves the bar.
            normalColor: frame.outgoing && root.karaoke ? sungColor : root.barStyle.color
            pendingColor: Theme.widgetTextColor
            sungColor: root.barStyle.customColor ? root.barStyle.color : Theme.primary
            font.family: root.barStyle.family || resolvedFontFamily
            font.pixelSize: customFont && frame.stacked
                ? Math.min(root.barStyle.size, Math.max(minimumPixelSize, Math.floor(width))) : root.barStyle.size
            font.weight: root.barStyle.weight
            fontSizeMode: customFont && !frame.stacked ? Text.VerticalFit : Text.FixedSize
            minimumPixelSize: root.barStyle.minimumSize
            horizontalAlignment: frame.stacked ? Text.AlignHCenter : Text.AlignLeft
            elide: frame.scrollable ? Text.ElideNone : Text.ElideRight
            wrapMode: frame.stacked ? Text.Wrap : Text.NoWrap
            maximumLineCount: frame.stacked ? 2 : 1
        }
    }

    component BarLyric: Item {
        id: block
        property bool stacked: false
        readonly property bool trailing: root.visualizerPosition === "right"
        readonly property bool backdrop: root.visualizerPosition === "background"
        readonly property real extra: visualizer.active && !backdrop
            ? (stacked ? visualizer.height + Theme.spacingXXS : visualizer.width + Theme.spacingXS) : 0
        readonly property bool live: visible && root.surfaceLive && root.shouldDisplay && !!Window.window?.visible
            && !Theme.reduceMotion && root.activeLine >= 0 && !!root.lyricLine && !root.lyrics?.pending
        readonly property bool canTransition: live && root.playing && root.barLyricEffect !== "none"
        readonly property bool canScroll: live && !stacked && root.scrollLongLyrics
        readonly property bool followSweep: canScroll && sweep.available
        property int lastIndex: -1
        property var lastLines: null
        property real progress: 1
        property real panOffset: 0

        implicitWidth: stacked ? current.implicitWidth : viewport.width + extra
        implicitHeight: viewport.height + (stacked ? extra : 0)
        width: stacked ? viewport.width : implicitWidth

        function finishTransition() {
            change.stop();
            progress = 1;
            previous.text = "";
        }

        function syncText() {
            const index = root.activeLine;
            const value = root.displayText;
            if (lastLines === root.lyricLines && lastIndex === index && current.text === value)
                return;
            const animate = canTransition && lastLines === root.lyricLines && lastIndex >= 0
                && index === lastIndex + 1 && current.text && current.text !== value && !change.running;
            finishTransition();
            if (animate) {
                root.chooseBarTransition();
                previous.text = current.text;
                previous.offset = current.offset;
            }
            lastLines = root.lyricLines;
            lastIndex = index;
            current.text = value;
            if (animate) {
                progress = 0;
                change.duration = Math.max(80, Math.min(300, root.cueDurationMs(index) * 0.55));
                change.start();
            }
            Qt.callLater(startPan);
        }

        function startPan() {
            pan.stop();
            panOffset = 0;
            if (followSweep || current.overflow <= 0)
                return;
            const available = root.cueDurationMs(root.activeLine);
            dwell.duration = Math.round(Math.min(750, available * 0.28));
            // Glide once, leaving the last words in view. Cap the speed on unusually dense lines.
            glide.duration = Math.round(Math.max(250, current.overflow * 6,
                Math.min(current.overflow * 22, available - dwell.duration - 300)));
            glide.to = current.overflow;
            pan.start();
        }

        Component.onCompleted: syncText()
        onCanTransitionChanged: if (!canTransition) finishTransition()
        onFollowSweepChanged: Qt.callLater(startPan)
        Connections {
            target: root
            function onDisplayTextChanged() { block.syncText(); }
            // Repeated lines still need a fresh scroll even when their text is identical.
            function onActiveLineChanged() { Qt.callLater(block.syncText); }
            function onLyricLinesChanged() { Qt.callLater(block.syncText); }
            function onBarLyricEffectChanged() { block.finishTransition(); }
        }

        NumberAnimation {
            id: change
            target: block
            property: "progress"
            to: 1
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.22, 0.08, 0.18, 1, 1, 1]
            onFinished: previous.text = ""
        }

        SequentialAnimation {
            id: pan
            paused: running && !root.playing
            PauseAnimation { id: dwell }
            NumberAnimation { id: glide; target: block; property: "panOffset" }
        }

        // Clip just the lyrics. The icon and waveform stay put while the text changes.
        Item {
            id: viewport
            // A reversed transition starts one incoming frame offscreen. The two edges meet even as the viewport resizes.
            readonly property real slideDistance: root.transitionEffect === "slide" ? previous.width
                : root.transitionEffect === "slideRight" ? -current.width : 0
            readonly property real rollDistance: root.transitionEffect === "roll" ? previous.height
                : root.transitionEffect === "rollDown" ? -current.height : 0
            x: !block.stacked && !block.trailing ? block.extra : 0
            y: block.stacked && !block.trailing ? block.extra : 0
            width: current.width + (previous.width - current.width) * (1 - block.progress)
            height: current.height + (previous.height - current.height) * (1 - block.progress)
            clip: true

            BarFrame {
                id: current
                stacked: block.stacked
                scrollable: block.canScroll
                // Keep the sung word in view when seeking within a long line.
                offset: block.followSweep ? Math.max(0, Math.min(overflow, (width + overflow) * sweep.progress - width / 2))
                    : block.panOffset
                phase: 1 - block.progress
                x: phase * viewport.slideDistance
                y: viewport.rollDistance ? phase * viewport.rollDistance : (parent.height - height) / 2
                onOverflowChanged: Qt.callLater(block.startPan)
            }

            BarFrame {
                id: previous
                outgoing: true
                stacked: block.stacked
                scrollable: block.canScroll
                phase: -block.progress
                visible: block.progress < 1
                Accessible.ignored: true
                x: phase * viewport.slideDistance
                y: viewport.rollDistance ? phase * viewport.rollDistance : (parent.height - height) / 2
            }
        }

        Loader {
            id: visualizer
            active: block.visible && !!outputMonitor.node
            z: -1
            width: block.stacked ? Math.min(viewport.width, Math.max(0, root.widgetThickness - 4))
                : block.backdrop ? viewport.width : Math.max(18, Math.round(root.effectiveIconSize * 1.25))
            height: block.stacked ? (block.backdrop ? viewport.height : Math.min(root.barStyle.size, viewport.width) + 2)
                : Math.min(viewport.height, Math.max(0, root.widgetThickness - 4))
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

    component TrackLabel: StyledText {
        id: label

        width: parent.width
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

    component PlaybackSelector: DActionButton {
        id: triggerButton

        required property Loader panel
        property bool devices: false
        readonly property var current: devices ? playerAudio.sink : root.activePlayer
        readonly property bool expanded: panel.sourceComponent === pickerComponent
        readonly property string label: devices ? "播放设备" : "收听来源"

        function nameFor(item) {
            if (devices)
                return AudioService.displayName(item) || "未知设备";
            return item?.identity || item?.desktopEntry || "未知播放器";
        }

        iconName: devices ? AudioService.sinkIcon(current) : "assistant_device"
        buttonSize: 32
        iconSize: 20
        backgroundColor: expanded ? Theme.primaryContainer : "transparent"
        iconColor: expanded ? Theme.accentOnPrimaryContainer : Theme.surfaceVariantText
        tooltipText: "切换" + label + (current ? "（当前：" + nameFor(current) + "）" : "")
        Accessible.name: tooltipText
        Accessible.expanded: expanded
        onClicked: panel.sourceComponent = expanded ? null : pickerComponent

        Component {
            id: pickerComponent

            PlaybackPicker {
                selector: triggerButton
                onDismissed: {
                    triggerButton.panel.sourceComponent = null;
                    triggerButton.forceActiveFocus();
                }
            }
        }
    }

    component PlaybackPicker: Rectangle {
        id: picker

        required property PlaybackSelector selector
        signal dismissed()
        readonly property bool devices: selector.devices
        // Match the DMS media panel, including its player exclusions and hidden outputs.
        readonly property var choices: {
            if (!devices)
                return MprisController.availablePlayers.filter(p => p && (p === root.activePlayer || !MprisController.isIdle(p)));
            if (!playerAudio.stream && !pending)
                return [];
            return AudioService.getAvailableSinks().filter(node => node && !node.isStream);
        }
        readonly property int rowHeight: Math.max(40, Math.ceil(Theme.fontSizeMedium * 1.6) + 2 * Theme.spacingS)
        property var pending: null
        property bool failed: false

        function moveStream(target) {
            const stream = playerAudio.stream;
            const serial = target.properties?.["object.serial"];
            if (!Number.isInteger(stream?.id) || stream.id <= 0 || !/^[1-9]\d*$/.test(serial)) {
                failed = true;
                return;
            }
            // WirePlumber takes the stream's node id but the sink's object serial.
            // Only the new PipeWire link confirms that the move actually took effect.
            const request = {stream, target};
            pending = request;
            failed = false;
            moveTimeout.restart();
            Proc.runCommand("", ["pw-metadata", "-n", "default", String(stream.id), "target.object", String(serial), "Spa:Id"],
                (output, code) => {
                    if (picker && pending === request && code !== 0)
                        moveFailed();
                }, 0, moveTimeout.interval, picker);
        }

        function moveFailed() {
            moveTimeout.stop();
            pending = null;
            failed = true;
        }

        Timer {
            id: moveTimeout
            interval: 2500
            onTriggered: picker.moveFailed()
        }

        onChoicesChanged: {
            if (pending && !choices.includes(pending.target))
                moveFailed();
        }

        Connections {
            target: playerAudio
            enabled: !!picker.pending
            function onSinkChanged() {
                if (playerAudio.sink && playerAudio.stream === picker.pending.stream && playerAudio.sink === picker.pending.target)
                    picker.dismissed();
            }
            function onCandidatesChanged() {
                // Active links can briefly disappear while WirePlumber reconnects.
                if (!playerAudio.candidates.includes(picker.pending.stream))
                    picker.moveFailed();
            }
        }

        implicitHeight: options.y + options.height + Theme.spacingXS
        color: Qt.alpha(Theme.cardSurface, 1)
        radius: Theme.spacingM
        Keys.onEscapePressed: dismissed()

        Component.onCompleted: {
            if (devices)
                AudioService.addRef();
            options.forceActiveFocus();
        }
        Component.onDestruction: if (devices) AudioService.removeRef()

        StyledText {
            id: heading
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingM
            anchors.right: closeButton.left
            anchors.verticalCenter: closeButton.verticalCenter
            text: !picker.devices ? "收听来源" : picker.pending ? "正在切换播放设备…"
                : picker.failed ? "切换失败，请重试" : "播放设备（当前播放器）"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.NoWrap
        }

        DActionButton {
            id: closeButton
            anchors.right: parent.right
            anchors.rightMargin: Theme.spacingXS
            y: Theme.spacingXS
            buttonSize: 32
            iconSize: 18
            iconName: "close"
            tooltipText: "关闭" + picker.selector.label + "列表"
            onClicked: picker.dismissed()
        }

        DListView {
            id: options
            objectName: "playbackChoices"
            x: Theme.spacingXS
            y: closeButton.y + closeButton.height
            width: parent.width - 2 * x
            spacing: Theme.spacingXXS
            height: Math.min(5, Math.max(1, count)) * (picker.rowHeight + spacing) - spacing
            clip: true
            fadeEdges: false
            model: picker.choices
            currentIndex: Math.max(0, picker.choices.indexOf(picker.selector.current))
            Accessible.name: heading.text

            StyledText {
                anchors.centerIn: parent
                visible: options.count === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: !picker.devices ? "暂无可用的播放器"
                    : !AudioService.pipewireReady ? "暂无可用的播放设备"
                    : playerAudio.pid < 0 ? "正在查找播放器…"
                    : !playerAudio.candidates.length ? "未找到当前播放器的音频流"
                    : !playerAudio.stream ? "无法区分多个播放音频流" : "暂无可用的播放设备"
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeMedium
            }

            delegate: DListItem {
                id: choice
                required property int index
                required property var modelData
                readonly property string label: {
                    const name = picker.selector.nameFor(modelData);
                    if (picker.devices)
                        return name;
                    return [name, modelData?.trackTitle, modelData?.trackArtist].filter(Boolean).join(" · ");
                }
                width: options.width
                height: picker.rowHeight
                firstInGroup: index === 0
                lastInGroup: index === options.count - 1
                isSelected: modelData === picker.selector.current
                // ListView moves focus with the arrow keys without setting the button's visualFocus.
                border.width: activeFocus && !isSelected ? 2 : 0
                border.color: Theme.focusRingColor
                Accessible.name: caption.text
                tooltipText: caption.truncated ? caption.text : ""
                property var pressedStream
                onPressed: pressedStream = playerAudio.stream
                onClicked: {
                    if (!modelData || !picker.choices.includes(modelData) || picker.pending)
                        return;
                    if (picker.devices && !isSelected) {
                        if (pressedStream === playerAudio.stream)
                            picker.moveStream(modelData);
                        return;
                    }
                    if (!isSelected)
                        MprisController.setActivePlayer(modelData);
                    picker.dismissed();
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spacingM
                    anchors.rightMargin: Theme.spacingM
                    spacing: Theme.spacingS

                    DIcon {
                        name: picker.devices ? AudioService.sinkIcon(choice.modelData)
                            : choice.modelData?.isPlaying ? "equalizer" : "music_note"
                        size: 20
                        color: choice.contentColor
                    }
                    StyledText {
                        id: caption
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: choice.label.replace(/\s+/g, " ")
                        color: choice.contentColor
                        font.pixelSize: Theme.fontSizeMedium
                        wrapMode: Text.NoWrap
                    }
                    DIcon {
                        visible: choice.isSelected
                        name: "check"
                        size: 20
                        color: choice.contentColor
                    }
                }
            }
        }
    }

    component PlaybackProgress: Loader {
        id: progress

        required property bool showing
        signal seeked()
        readonly property var player: root.activePlayer

        // Include the spacing above and below the thin track in the drag target.
        width: parent.width
        height: Math.max(24, 2 * Theme.spacingS + 8)
        active: showing && root.seekDuration > 0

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
            target: progress.player
            function onTrackChanged() { progress.discardSeek(); }
            function onCanSeekChanged() { progress.discardSeek(); }
        }

        Widgets.DDivider {
            anchors.verticalCenter: parent.verticalCenter
            visible: !progress.active
            color: Qt.alpha(Theme.surfaceText, 0.12)
        }

        sourceComponent: Component {
            id: seekControl

            Widgets.DSeekbar {
                id: seekbar
                activePlayer: progress.player
                stableLength: root.seekDuration
                Component.onCompleted: ++lyricClock.progressUsers
                Component.onDestruction: --lyricClock.progressUsers
                value: isSeeking && seekPreviewRatio >= 0 ? seekPreviewRatio : ratioForPosition(lyricClock.position)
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
                        lyricClock.reset(Math.max(0.1, committedSeekRatio * stableLength), false);
                        progress.seeked();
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

    popoutWidth: 420
    popoutContent: Component {
        Item {
            id: popoutSurface

            property var parentPopout: null
            readonly property bool showing: visible && (parentPopout?.shouldBeVisible ?? true)
            // Extend the cover into half of PluginPopout's padding on all four sides.
            readonly property real halfPadding: PopoutMetrics.contentPadding / 2
            // Keep the text rectangle inside the cover's rounded corners, even at the end of the list.
            readonly property real contentInset: Math.max(Theme.spacingM, Math.ceil(Math.min(backdrop.radius, backdrop.width / 2) / 3))
            // A short or missing transcript still needs enough room to choose a player or output.
            implicitHeight: Math.max(popoutColumn.implicitHeight, selectionPanel.item
                ? selectionPanel.y - popoutColumn.y + selectionPanel.height : 0) + 2 * (contentInset - halfPadding)
            Component.onCompleted: ++playerAudio.popouts
            Component.onDestruction: --playerAudio.popouts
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
                activePlayer: root.activePlayer
                artUrl: root.playerAvailable && TrackArtService.artReadyFor(root.activePlayer) ? TrackArtService.resolvedArtUrl : ""
                radius: Math.max(0, Theme.windowRadius - popoutSurface.halfPadding)
            }

            Column {
                id: popoutColumn
                anchors.left: backdrop.left
                anchors.right: backdrop.right
                anchors.top: backdrop.top
                anchors.margins: popoutSurface.contentInset
                clip: true

                GridLayout {
                    id: nowPlaying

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

                        // Keep the text and playback targets still while browsing the lyrics.
                        DActionButton {
                            anchors.centerIn: parent
                            visible: transcript.browsing && transcript.activeLine >= 0
                            iconName: "my_location"
                            tooltipText: "回到当前歌词"
                            Accessible.name: tooltipText
                            buttonSize: parent.width
                            radius: albumArt.cornerRadius
                            iconSize: 24
                            backgroundColor: Qt.alpha(Theme.primaryContainer, albumArt.hasRenderedImage ? 0.8 : 1)
                            iconColor: Theme.accentOnPrimaryContainer
                            onClicked: transcript.resumeFollowing()
                        }
                    }

                    Column {
                        id: trackInfo
                        readonly property string title: root.trackTitle.trim().replace(/\s+/g, " ")
                        readonly property string artist: root.trackArtist.trim().replace(/\s+/g, " ")

                        Layout.fillWidth: true
                        Layout.preferredWidth: 0

                        TrackLabel {
                            text: trackInfo.title || trackInfo.artist
                            font.pixelSize: Theme.fontSizeLarge
                            font.weight: Font.DemiBold
                            color: Theme.surfaceText
                        }

                        TrackLabel {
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
                            panel: selectionPanel
                        }

                        DActionButton {
                            iconName: "skip_previous"
                            tooltipText: "上一首"
                            Accessible.name: tooltipText
                            buttonSize: 36
                            iconSize: 22
                            iconFilled: true
                            iconColor: Theme.surfaceText
                            enabled: !!root.activePlayer?.canGoPrevious
                            onClicked: root.activePlayer?.previous()
                        }

                        DActionButton {
                            iconName: root.playing ? "pause" : "play_arrow"
                            tooltipText: root.playing ? "暂停" : "播放"
                            Accessible.name: tooltipText
                            buttonSize: 40
                            iconSize: 24
                            iconFilled: true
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
                            iconSize: 22
                            iconFilled: true
                            iconColor: Theme.surfaceText
                            enabled: !!root.activePlayer?.canGoNext
                            onClicked: root.activePlayer?.next()
                        }

                        PlaybackSelector {
                            panel: selectionPanel
                            devices: true
                        }
                    }
                }

                PlaybackProgress {
                    id: progressStrip
                    showing: popoutSurface.showing
                    onSeeked: if (root.timedLyrics) transcript.resetFollowing()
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
                    enabled: !selectionPanel.item
                    width: parent.width
                    height: Math.min(contentHeight, 360)
                    clip: true
                    // Part of the gap now belongs to the row's hover background.
                    spacing: (root.translateLyrics ? Theme.spacingM : Theme.spacingS) - 2 * Theme.spacingXXS
                    model: root.lyricLines || []
                    // Reserve enough space below the final cue to reach the same center as earlier cues.
                    bottomMargin: root.timedLyrics && scrollable ? height - popupCenterY : 0
                    currentIndex: -1
                    cacheBuffer: 0
                    boundsBehavior: Flickable.StopAtBounds

                    readonly property bool showing: visible && popoutSurface.showing
                    readonly property bool scrollable: contentHeight > height
                    // Express the whole popout's midpoint in list coordinates, including changes to the header.
                    readonly property real popupCenterY: Math.max(0, popoutSurface.height / 2 - popoutColumn.y - y)
                    readonly property int activeLine: root.activeLine
                    property bool browsing: false
                    property bool positioned: false
                    property int lastLine: -1
                    property real focusProgress: 1
                    readonly property bool animationsAllowed: showing && !Theme.reduceMotion
                    readonly property bool motionEnabled: animationsAllowed && !browsing && !hold.pressed
                    readonly property var scrollCurve: [0.26, 0.06, 0.2, 1, 1, 1]

                    function stopMotion() {
                        scroll.stop();
                        focusIn.stop();
                        focusProgress = 1;
                    }

                    function resumeFollowing() {
                        browsing = false;
                        resumeTimer.stop();
                        cancelFlick();
                        Qt.callLater(followCurrent);
                    }

                    function resetFollowing() {
                        stopMotion();
                        positioned = false;
                        lastLine = -1;
                        resumeFollowing();
                    }

                    function moveDuration(index) {
                        // DMS derives move (seconds) from the gap to the preceding cue.
                        const move = root.lyricLines[index]?.move;
                        const pace = Number.isFinite(move) ? Math.max(300, Math.min(520, move * 750)) : 420;
                        return Math.round(Math.max(90, Math.min(pace, root.cueDurationMs(index) * 0.6)));
                    }

                    function followCurrent() {
                        // A seek can queue this call just before the popout loader detaches the view.
                        if (!Window.window || !showing || browsing || moving || hold.pressed || !count || height <= 0 || !root.timedLyrics)
                            return;
                        const index = Math.max(0, activeLine);
                        if (index >= count)
                            return;
                        forceLayout();
                        // Let ListView instantiate distant rows before using their actual wrapped heights.
                        const jump = !positioned || !itemAtIndex(index) || (lastLine >= 0 && Math.abs(index - lastLine) > 4);
                        if (jump) {
                            stopMotion();
                            positioned = true;
                            positionViewAtIndex(index, ListView.Center);
                            forceLayout();
                        }
                        const row = itemAtIndex(index);
                        if (!row)
                            return;
                        // Keep the list at the top until the active cue reaches the center. Tall cues start at the top.
                        const centered = row.y - Math.max(0, popupCenterY - row.height / 2);
                        const target = scrollable ? Math.max(originY, Math.round(centered)) : originY;
                        const changed = lastLine !== activeLine;
                        const duration = moveDuration(index);
                        if (changed) {
                            focusIn.stop();
                            focusProgress = 1;
                            if (!jump && scrollable && motionEnabled && root.playing && lastLine >= 0 && activeLine === lastLine + 1) {
                                focusIn.duration = duration;
                                focusIn.start();
                            }
                            lastLine = activeLine;
                        }
                        if (scroll.running && scroll.to === target && motionEnabled)
                            return;
                        // The two fonts can settle on successive layout passes before the first animation frame.
                        const retarget = scroll.running ? Math.abs(contentY - scroll.from) > 1 : !changed;
                        scroll.stop();
                        if (jump || !motionEnabled || Math.abs(contentY - target) < 1) {
                            contentY = target;
                        } else {
                            // Translation and font changes can move a row mid-flight. Correct from here, without another slow start.
                            scroll.duration = retarget ? Math.min(duration, 220) : duration;
                            scroll.easing.bezierCurve = retarget ? [0.15, 0.55, 0.28, 1, 1, 1] : scrollCurve;
                            scroll.from = contentY;
                            scroll.to = target;
                            scroll.start();
                        }
                    }

                    onAnimationsAllowedChanged: {
                        if (!animationsAllowed) {
                            stopMotion();
                            if (Theme.reduceMotion)
                                Qt.callLater(followCurrent);
                        }
                    }
                    onModelChanged: resetFollowing()
                    onShowingChanged: resetFollowing()
                    onActiveLineChanged: Qt.callLater(followCurrent)
                    onScrollableChanged: Qt.callLater(followCurrent)
                    onPopupCenterYChanged: Qt.callLater(followCurrent)
                    onHeightChanged: Qt.callLater(followCurrent)
                    onWidthChanged: Qt.callLater(followCurrent)
                    onMovementStarted: {
                        scroll.stop();
                        resumeTimer.stop();
                        browsing = root.timedLyrics;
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
                        paused: running && hold.pressed
                        easing.type: Easing.BezierSpline
                    }

                    NumberAnimation {
                        id: focusIn
                        target: transcript
                        property: "focusProgress"
                        paused: running && hold.pressed
                        from: 0
                        to: 1
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: transcript.scrollCurve
                    }

                    delegate: LyricText {
                        id: row
                        required property var modelData
                        required property int index
                        lineIndex: index
                        activeLine: transcript.activeLine
                        width: transcript.width
                        originalText: root.originalLineText(modelData, root.timedLyrics)
                        // Save the visible positions before the new font sizes reflow the column.
                        // Interpolate the difference without asking ListView to rewrap on every frame.
                        property real oldCenter: 0
                        property real oldHeight: 0
                        onActiveLineChanged: {
                            oldCenter = y + height / 2 + shift.y;
                            oldHeight = height * scale;
                        }
                        readonly property real remaining: oldHeight > 0 ? 1 - transcript.focusProgress : 0
                        transform: Translate {
                            id: shift
                            y: (row.oldCenter - row.y - row.height / 2) * row.remaining
                        }
                        transformOrigin: root.lyricAlignment === Text.AlignLeft ? Item.Left
                            : root.lyricAlignment === Text.AlignRight ? Item.Right : Item.Center
                        scale: {
                            // When a second line appears, keep it inside the space vacated by its neighbors.
                            const start = Math.min(highlighted ? 0.94 : 1, (oldHeight + transcript.spacing) / Math.max(1, height));
                            return 1 - (1 - start) * remaining;
                        }
                        opacity: {
                            if (hovered || !transcript.motionEnabled || !transcript.scrollable || transcript.activeLine < 0)
                                return 1;
                            if (highlighted)
                                return 0.75 + 0.25 * transcript.focusProgress;
                            const top = y + shift.y - transcript.contentY;
                            const inset = Math.min(top + height, transcript.height - top);
                            return 0.16 + 0.84 * Math.min(1, Math.max(0, inset / 56));
                        }
                        onPlayed: {
                            // A clicked cue already has a visible target. Clear any pending shift before another tap.
                            transcript.stopMotion();
                            transcript.lastLine = transcript.activeLine;
                            transcript.resumeFollowing();
                        }
                        // Translation arrival and wrapping can move the active row without changing its index.
                        onYChanged: if (highlighted) Qt.callLater(transcript.followCurrent)
                        onHeightChanged: if (highlighted) Qt.callLater(transcript.followCurrent)
                    }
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
    }
}
