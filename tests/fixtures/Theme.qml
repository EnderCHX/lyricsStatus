pragma Singleton
import QtQuick

QtObject {
    property real cornerRadius: windowRadius
    property bool reduceMotion: false
    property color cardSurface: "#323232"
    property var expressiveDurations: ({expressiveEffects: 80})
    property var expressiveCurves: ({expressiveEffects: [0.2, 0, 0.3, 1, 1, 1]})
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
    property color primary: "yellow"
    property color onPrimary: Qt.rgba(0, 0, 0, 1)
    property color surfaceVariantText: "#ddd"
    property color widgetTextColor: "#fff"
    function barIconSize() { return 24; }
    function barTextSize() { return 14; }
}
