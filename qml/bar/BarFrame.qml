pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import "../lyrics"

Item {
    id: frame
    required property BarState bar
    readonly property LyricStyle textStyle: bar.style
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
    width: stacked ? label.width : Math.min(implicitWidth, frame.bar.maxTextWidth)
    clip: overflow > 0
    transformOrigin: stacked ? Item.Center : Item.Left
    scale: frame.bar.transitionEffect === "zoom" ? 1 - phase * 0.14 : 1
    opacity: frame.bar.transitionEffect === "fade" || frame.bar.transitionEffect === "zoom"
        ? Math.max(0, 1 - Math.abs(phase) * 1.6) : 1 - Math.abs(phase) * 0.6

    KaraokeText {
        id: label
        sweep: frame.bar.session.highlight
        readonly property bool customFont: frame.textStyle.customSize || !!frame.textStyle.family
        x: -Theme.snap(Math.min(frame.offset, frame.overflow), Window.window?.devicePixelRatio)
        width: frame.stacked ? Math.min(frame.bar.maxTextWidth, customFont ? frame.bar.widgetThickness : 128)
            : Math.min(implicitWidth, frame.bar.maxTextWidth)
        height: customFont && !frame.stacked ? Math.min(implicitHeight, frame.bar.widgetThickness) : implicitHeight
        isCurrent: !frame.outgoing && frame.bar.surfaceLive && !!Window.window?.visible
        // Keep the completed line lit as it leaves the bar.
        normalColor: frame.outgoing && frame.bar.session.karaoke ? sungColor : frame.textStyle.color
        pendingColor: Theme.widgetTextColor
        sungColor: frame.textStyle.customColor ? frame.textStyle.color : Theme.primary
        font.family: frame.textStyle.family || resolvedFontFamily
        font.pixelSize: customFont && frame.stacked
            ? Math.min(frame.textStyle.size, Math.max(minimumPixelSize, Math.floor(width))) : frame.textStyle.size
        font.weight: frame.textStyle.weight
        fontSizeMode: customFont && !frame.stacked ? Text.VerticalFit : Text.FixedSize
        minimumPixelSize: frame.textStyle.minimumSize
        horizontalAlignment: frame.stacked ? Text.AlignHCenter : Text.AlignLeft
        elide: frame.scrollable ? Text.ElideNone : Text.ElideRight
        wrapMode: frame.stacked ? Text.Wrap : Text.NoWrap
        maximumLineCount: frame.stacked ? 2 : 1
    }
}
