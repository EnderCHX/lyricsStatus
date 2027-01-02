.pragma library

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

function originalLineText(line, synced) {
    const value = synced ? line?.x : line;
    return String(value || "").replace(/\s*\n\s*/g, " / ").trim();
}
