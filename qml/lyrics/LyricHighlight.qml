pragma ComponentBehavior: Bound

import QtQuick
import qs.Common

// Only the current cue needs frame updates. Seeks, pauses and corrections
// set position directly in clock.update(), even with the popout closed.
FrameAnimation {
    id: sweep
    property real position: 0
    property int users: 0
    required property PlaybackClock clock
    required property LyricStyle style
    required property string originalLyric
    required property bool enabled

    readonly property Connections clockEvents: Connections {
        target: sweep.clock
        function onSampled(seconds) { sweep.position = seconds; }
    }
    Component.onCompleted: position = clock.position

    readonly property var cue: enabled && !Theme.reduceMotion && originalLyric
        ? clock.lines?.[clock.index] : null
    readonly property real end: {
        if (!cue)
            return 0;
        const next = clock.lines?.[clock.index + 1]?.t;
        const until = Number.isFinite(next) && next > cue.t ? next : clock.duration;
        return Number.isFinite(cue.e) && cue.e > cue.t
            ? (until > cue.t ? Math.min(cue.e, until) : cue.e) : until;
    }
    readonly property bool available: !!cue && end > cue.t
    running: users > 0 && available && clock.anchorRate > 0 && position < (spans[spans.length - 1]?.e ?? end)
    onTriggered: position = clock.currentTime()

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
        return text.trim() === originalLyric ? result : [];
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

    readonly property FontMetrics wordMetrics: FontMetrics {
        font.family: sweep.style.family || Application.font.family
        font.pixelSize: sweep.style.size
        font.weight: sweep.style.weight
    }
}
