pragma ComponentBehavior: Bound

import QtQuick
import qs.Services
import "Lrc.js" as Lrc

// A widget owns one session, shared by both bar orientations and every popup.
QtObject {
    id: session
    required property var activePlayer
    required property var lyrics
    required property var settings

    readonly property bool playerAvailable: !!activePlayer
    readonly property bool playing: playerAvailable && activePlayer.isPlaying
    readonly property bool shouldSubscribe: playerAvailable && (!settings.onlyWhenPlaying || playing)
    readonly property LyricsSubscription subscription: LyricsSubscription {
        active: session.shouldSubscribe && LyricsService.allowed
    }

    readonly property bool karaoke: (settings.karaoke ?? true) === true
    readonly property bool translateLyrics: settings.translateLyrics === true
    readonly property LyricStyle playedStyle: LyricStyle { overrides: session.settings.playedLyricStyle }
    readonly property LyricStyle currentStyle: LyricStyle { current: true; overrides: session.settings.currentLyricStyle }
    readonly property LyricStyle upcomingStyle: LyricStyle { overrides: session.settings.upcomingLyricStyle }
    readonly property int lyricAlignment: {
        switch (settings.lyricAlignment) {
        case "center": return Text.AlignHCenter;
        case "right": return Text.AlignRight;
        default: return Text.AlignLeft;
        }
    }

    readonly property var lrcLines: lyrics?.synced ? null : Lrc.parseLrc(lyrics?.plainLines)
    readonly property bool timedLyrics: !!lyrics?.synced || !!lrcLines
    readonly property var lyricLines: lyrics?.synced ? lyrics.lines : lrcLines ?? lyrics?.plainLines
    readonly property var readyLyrics: subscription.active && lyrics && !lyrics.pending && !lyrics.settling && !lyrics.refreshPending
        ? lyrics : null
    readonly property PlaybackClock clock: PlaybackClock {
        activePlayer: session.activePlayer
        lines: player && session.timedLyrics && session.readyLyrics?.player === player
            ? session.lyricLines : null
    }
    readonly property int activeLine: clock.index
    readonly property bool canSeekLines: lyrics?.synced
        ? playerAvailable && lyrics.player === activePlayer && !lyrics.settling && !!lyrics.canSeekLines
        : !!clock.lines && !!activePlayer?.canSeek && clock.duration > 0

    readonly property TranslationQueue translations: TranslationQueue {
        // DMS can replace the lines on the same controller without changing tracks.
        translationLines: session.translateLyrics && session.readyLyrics
            && (session.readyLyrics.player === undefined || session.readyLyrics.player === session.activePlayer)
            ? session.lyricLines : null
        activeLine: session.activeLine
        timedLyrics: session.timedLyrics
    }
    readonly property LyricHighlight highlight: LyricHighlight {
        clock: session.clock
        style: session.currentStyle
        originalLyric: session.originalLyric
        enabled: session.karaoke && session.timedLyrics
    }

    readonly property string originalLyric: {
        if (!lyrics || !Array.isArray(lyricLines))
            return "";
        if (timedLyrics)
            return Lrc.originalLineText(lyricLines[activeLine], true);
        for (const line of lyricLines) {
            const value = Lrc.originalLineText(line, false);
            if (value)
                return value;
        }
        return "";
    }
    readonly property string lyricLine: translations.translationFor(originalLyric) || originalLyric
    readonly property string statusLine: {
        if (!playerAvailable)
            return "";
        if ((settings.showLoading ?? true) && lyrics?.pending)
            return "Loading lyrics…";
        if (lyricLine)
            return lyricLine;
        if (settings.showFallbackTitle ?? true)
            return activePlayer?.trackTitle || activePlayer?.trackArtist || "";
        return "";
    }

    function lineText(line) {
        return Lrc.originalLineText(line, timedLyrics);
    }

    function canSeekLine(index) {
        const cue = lyricLines?.[index];
        return canSeekLines && Number.isFinite(cue?.t) && cue.t >= 0 && !!cue.x?.trim();
    }

    function seekToLine(index) {
        if (!canSeekLine(index))
            return false;
        const cue = lyricLines[index];
        const duration = lyrics.synced ? lyrics.duration : clock.duration;
        const target = Math.max(0.1, Math.min(cue.t, duration * 0.99));
        if (lyrics.synced) {
            if (!lyrics.seekToLine(index))
                return false;
        } else {
            activePlayer.position = target;
        }
        clock.reset(target, false);
        return true;
    }
}
