pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import "../lyrics"

ListView {
    id: transcript
    required property LyricSession session
    required property real popupCenterY
    required property bool showing
    height: Math.min(contentHeight, 360)
    clip: true
    // Part of the gap now belongs to the row's hover background.
    spacing: (transcript.session.translateLyrics ? Theme.spacingM : Theme.spacingS) - 2 * Theme.spacingXXS
    model: transcript.session.lyricLines || []
    // Reserve enough space below the final cue to reach the same center as earlier cues.
    bottomMargin: transcript.session.timedLyrics && scrollable ? height - popupCenterY : 0
    currentIndex: -1
    cacheBuffer: 0
    boundsBehavior: Flickable.StopAtBounds

    readonly property bool scrollable: contentHeight > height
    readonly property int activeLine: transcript.session.activeLine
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
        const move = transcript.session.lyricLines[index]?.move;
        const pace = Number.isFinite(move) ? Math.max(300, Math.min(520, move * 750)) : 420;
        return Math.round(Math.max(90, Math.min(pace, transcript.session.clock.cueDurationMs(index) * 0.6)));
    }

    function followCurrent() {
        // A seek can queue this call just before the popout loader detaches the view.
        if (!Window.window || !showing || browsing || moving || hold.pressed || !count || height <= 0 || !transcript.session.timedLyrics)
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
            if (!jump && scrollable && motionEnabled && transcript.session.playing && lastLine >= 0 && activeLine === lastLine + 1) {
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
        browsing = transcript.session.timedLyrics;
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

    delegate: LyricRow {
        session: transcript.session
        id: row
        required property var modelData
        required property int index
        lineIndex: index
        activeLine: transcript.activeLine
        width: transcript.width
        originalText: transcript.session.lineText(modelData)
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
        transformOrigin: transcript.session.lyricAlignment === Text.AlignLeft ? Item.Left
            : transcript.session.lyricAlignment === Text.AlignRight ? Item.Right : Item.Center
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
