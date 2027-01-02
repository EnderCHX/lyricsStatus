pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import Quickshell.Services.Pipewire

// Tap the selected player's stream before it mixes with other applications.
PwNodePeakMonitor {
    id: outputMonitor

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

    readonly property Timer sampleTimer: Timer {
        interval: Theme.reduceMotion ? 140 : 60
        running: outputMonitor.enabled && (outputMonitor.samples.length > 0 || outputMonitor.pendingPeak > 0 || outputMonitor.inputLevel > 0)
        repeat: true
        onTriggered: outputMonitor.sample()
    }
}
