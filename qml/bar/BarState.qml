pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import "../lyrics"

QtObject {
    id: state
    required property LyricSession session
    required property var settings
    required property bool surfaceLive
    required property real widgetThickness
    required property int effectiveIconSize
    required property int textSize

    readonly property bool showIcon: settings.showIcon ?? true
    readonly property bool scrollLongLyrics: (settings.scrollLongLyrics ?? true) === true
    // Inherit DMS's preference until the user makes a local choice.
    readonly property bool showVisualizer: (settings.showVisualizer ?? SettingsData.audioVisualizerEnabled) === true
    readonly property string visualizerPosition: {
        const position = settings.visualizerPosition;
        return position === "right" || position === "background" ? position : "left";
    }
    readonly property int maxCharacters: Math.max(12, Number(settings.maxCharacters ?? 64))
    readonly property int maxTextWidth: Math.max(80, Number(settings.maxTextWidth ?? 320))
    readonly property LyricStyle style: LyricStyle {
        bar: true
        barTextSize: state.textSize
        overrides: state.settings.barLyricStyle
    }

    readonly property int activeLine: session.activeLine
    readonly property string displayText: {
        const text = session.statusLine;
        if (text.length <= maxCharacters)
            return text;
        return text.slice(0, maxCharacters - 1).replace(/\s+$/, "") + "…";
    }
    readonly property bool shouldDisplay: session.shouldSubscribe && displayText.length > 0
    readonly property bool canAnimate: surfaceLive && shouldDisplay && !Theme.reduceMotion
        && activeLine >= 0 && !!session.lyricLine && !session.lyrics?.pending

    // Choose once per transition, shared by both orientations and both frames.
    readonly property var animations: ["roll", "rollDown", "slide", "slideRight", "fade", "zoom"]
    readonly property string effect: {
        const value = settings.barLyricEffect;
        return animations.includes(value) || value === "random" || value === "none" ? value : "roll";
    }
    property string transitionEffect: ""
    property int transitionLine: -1
    onActiveLineChanged: if (transitionLine !== activeLine) transitionLine = -1

    function chooseTransition() {
        if (transitionLine === activeLine)
            return;
        transitionLine = activeLine;
        if (effect === "random") {
            const choices = animations.filter(value => value !== transitionEffect);
            transitionEffect = choices[Math.floor(Math.random() * choices.length)];
        } else {
            transitionEffect = effect;
        }
    }
}
