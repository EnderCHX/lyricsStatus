pragma Singleton
import QtQuick

QtObject {
    readonly property real segmentGap: 2
    readonly property real segmentInnerRadius: 4
    function widgetStyle(config) { return "default"; }
    function widgetFill(config) { return "transparent"; }
    function pillRadius(thickness, style) { return thickness / 2; }
    function cornerRadius(joined, progress, radius) { return radius; }
}
