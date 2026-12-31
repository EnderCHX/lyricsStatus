pragma Singleton
import QtQuick

QtObject {
    property real cornerRadius: windowRadius
    property real cornerRadiusXS: 4
    property bool reduceMotion: false
    property color cardSurface: "#323232"
    property var expressiveDurations: ({expressiveEffects: 80, expressiveFastSpatial: 80, expressiveDefaultSpatial: 80})
    readonly property var curve: [0.2, 0, 0.3, 1, 1, 1]
    property var expressiveCurves: ({expressiveEffects: curve, expressiveFastSpatial: curve, expressiveDefaultSpatial: curve})
    property real windowRadius: 24
    property real spacingXXS: 2
    property real spacingXS: 4
    property real spacingS: 8
    property real spacingM: 12
    property real spacingL: 16
    property real fontSizeSmall: 12
    property real fontSizeMedium: 14
    property real fontSizeLarge: 16
    property real fontWeightMedium: 500
    property color surfaceText: "#eee"
    property color error: "red"
    property color outline: "#777"
    property real dividerWidth: 1
    property color primary: "yellow"
    property color primaryContainer: "#494539"
    property color accentOnPrimaryContainer: "#ffeda4"
    property color onPrimary: Qt.rgba(0, 0, 0, 1)
    property color surfaceVariantText: "#ddd"
    property color widgetTextColor: "#fff"
    property color widgetIconColor: "#fff"
    property color onSurface: "#fff"
    property color onSurface_12: Qt.alpha(onSurface, 0.12)
    property color onSurface_38: Qt.alpha(onSurface, 0.38)
    property color focusRingColor: primary
    property string elevationLightDirection: "autoBar"
    property int listItemHeight: 40
    property int focusRingOffset: 2
    function withAlpha(color, alpha) { return Qt.alpha(color, alpha); }
    function fullRadius(width, height) { return Math.min(width, height) / 2; }
    function snap(value, dpr) { return Math.round(value * dpr) / dpr; }
    function barIconSize() { return 24; }
    function barThickness(padding, dpr) { return 40 + padding; }
    function barTextSize(thickness, scale, maximize) {
        return Math.round((maximize ? fontSizeLarge : fontSizeMedium) * (scale ?? 1));
    }
}
