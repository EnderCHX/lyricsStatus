pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import "../audio"

Item {
    id: block
    required property BarState bar
    required property WaveformMonitor monitor
    property bool stacked: false
    readonly property bool trailing: bar.visualizerPosition === "right"
    readonly property bool backdrop: bar.visualizerPosition === "background"
    readonly property real extra: visualizer.active && !backdrop
        ? (stacked ? visualizer.height + Theme.spacingXXS : visualizer.width + Theme.spacingXS) : 0
    readonly property bool live: visible && bar.canAnimate && !!Window.window?.visible
    readonly property bool canTransition: live && bar.session.playing && bar.effect !== "none"
    readonly property bool canScroll: live && !stacked && bar.scrollLongLyrics
    readonly property bool followSweep: canScroll && bar.session.highlight.available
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
        const index = bar.activeLine;
        const value = bar.displayText;
        const lines = bar.session.lyricLines;
        if (lastLines === lines && lastIndex === index && current.text === value)
            return;
        const animate = canTransition && lastLines === lines && lastIndex >= 0
            && index === lastIndex + 1 && current.text && current.text !== value && !change.running;
        finishTransition();
        if (animate) {
            bar.chooseTransition();
            previous.text = current.text;
            previous.offset = current.offset;
        }
        lastLines = lines;
        lastIndex = index;
        current.text = value;
        if (animate) {
            progress = 0;
            change.duration = Math.max(80, Math.min(300, bar.session.clock.cueDurationMs(index) * 0.55));
            change.start();
        }
        Qt.callLater(startPan);
    }

    function startPan() {
        pan.stop();
        panOffset = 0;
        if (followSweep || current.overflow <= 0)
            return;
        const available = bar.session.clock.cueDurationMs(bar.activeLine);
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
        target: block.bar
        function onEffectChanged() { block.finishTransition(); }
        function onDisplayTextChanged() { block.syncText(); }
        // Repeated lines still need a fresh scroll even when their text is identical.
        function onActiveLineChanged() { Qt.callLater(block.syncText); }
    }
    Connections {
        target: block.bar.session
        function onLyricLinesChanged() { Qt.callLater(block.syncText); }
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
        paused: running && !block.bar.session.playing
        PauseAnimation { id: dwell }
        NumberAnimation { id: glide; target: block; property: "panOffset" }
    }

    // Clip just the lyrics. The icon and waveform stay put while the text changes.
    Item {
        id: viewport
        // A reversed transition starts one incoming frame offscreen. The two edges meet even as the viewport resizes.
        readonly property real slideDistance: block.bar.transitionEffect === "slide" ? previous.width
            : block.bar.transitionEffect === "slideRight" ? -current.width : 0
        readonly property real rollDistance: block.bar.transitionEffect === "roll" ? previous.height
            : block.bar.transitionEffect === "rollDown" ? -current.height : 0
        x: !block.stacked && !block.trailing ? block.extra : 0
        y: block.stacked && !block.trailing ? block.extra : 0
        width: current.width + (previous.width - current.width) * (1 - block.progress)
        height: current.height + (previous.height - current.height) * (1 - block.progress)
        clip: true

        BarFrame {
            id: current
            bar: block.bar
            stacked: block.stacked
            scrollable: block.canScroll
            // Keep the sung word in view when seeking within a long line.
            offset: block.followSweep ? Math.max(0, Math.min(overflow, (width + overflow) * block.bar.session.highlight.progress - width / 2))
                : block.panOffset
            phase: 1 - block.progress
            x: phase * viewport.slideDistance
            y: viewport.rollDistance ? phase * viewport.rollDistance : (parent.height - height) / 2
            onOverflowChanged: Qt.callLater(block.startPan)
        }

        BarFrame {
            id: previous
            outgoing: true
            bar: block.bar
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
        active: block.visible && !!block.monitor.node
        z: -1
        width: block.stacked ? Math.min(viewport.width, Math.max(0, block.bar.widgetThickness - 4))
            : block.backdrop ? viewport.width : Math.max(18, Math.round(block.bar.effectiveIconSize * 1.25))
        height: block.stacked ? (block.backdrop ? viewport.height : Math.min(block.bar.style.size, viewport.width) + 2)
            : Math.min(viewport.height, Math.max(0, block.bar.widgetThickness - 4))
        x: block.stacked ? (block.width - width) / 2 : block.trailing ? block.width - width : 0
        y: !block.stacked ? (block.height - height) / 2 : block.trailing ? block.height - height : 0
        sourceComponent: Waveform {
            monitor: block.monitor
            background: block.backdrop
        }
    }
}
