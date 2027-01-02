pragma ComponentBehavior: Bound

import QtQuick
import qs.Services

// Both kinds of timed lyrics and the seek bar use the same player clock.
// Quickshell's position is extrapolated and can miss a seek indefinitely.
Timer {
    id: lyricClock
    required property var activePlayer
    required property var lines
    readonly property var player: activePlayer?.positionSupported ? activePlayer : null
    readonly property real duration: player?.lengthSupported && Number.isFinite(player.length) && player.length > 0
        ? player.length : 0

    // Every correction must reach the highlighter, including seeks within one line.
    signal sampled(real seconds)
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
        sampled(at);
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
                if (!Number.isFinite(at) || at < 0 || (duration > 0 && at > duration))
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

    readonly property Connections playerEvents: Connections {
        target: lyricClock.player
        function onPositionChanged() {
            // DMS also emits synthetic position ticks, sometimes once per animation frame.
            if (!MprisController.refreshingPosition)
                lyricClock.reset(lyricClock.player.position, false);
        }
        function onTrackChanged() { lyricClock.reset(0); }
    }

    // Some players never emit Seeked, including while paused.
    readonly property Timer positionCheck: Timer {
        objectName: "lyricPositionCheck"
        interval: lyricClock.player?.isPlaying ? 300 : 1200
        repeat: true
        running: !!lyricClock.busName
        onTriggered: lyricClock.checkPosition()
    }

    // Leave time to read a short cue before the next transition, including at faster playback rates.
    function cueDurationMs(index) {
        const seconds = lines?.[index + 1]?.t - lines?.[index]?.t;
        return seconds > 0 ? seconds * 1000 / (lyricClock.speed > 0 ? lyricClock.speed : 1) : Infinity;
    }
}
