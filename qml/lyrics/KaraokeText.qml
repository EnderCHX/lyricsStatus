pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Widgets

StyledText {
    id: base
    required property LyricHighlight sweep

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
            Component.onCompleted: ++base.sweep.users
            Component.onDestruction: --base.sweep.users
            // Qt supplies the actual visual rows, including the short last
            // row. Accumulate widths once per layout, not once per frame.
            property var rows: []
            readonly property var lastRow: base.lineCount > 1 ? rows[rows.length - 1] : null
            readonly property real distance: base.sweep.progress * (lastRow?.end ?? base.contentWidth)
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
