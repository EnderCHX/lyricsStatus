pragma ComponentBehavior: Bound

import QtQuick
import qs.Common

// The settings preview and the live text must resolve the same overrides.
QtObject {
    property var overrides: ({})
    property bool bar: false
    property bool current: false
    property int barTextSize: Theme.fontSizeMedium

    readonly property int minimumSize: bar ? 8 : 10
    readonly property int maximumSize: bar ? 32 : 48
    readonly property int defaultSize: bar ? barTextSize : current ? Theme.fontSizeLarge : Theme.fontSizeMedium
    readonly property color defaultColor: bar ? Theme.widgetTextColor : current ? Theme.primary : Theme.surfaceText
    readonly property int weight: bar ? Font.Medium : current ? Font.DemiBold : Font.Normal

    readonly property bool customSize: Number.isInteger(overrides?.size)
        && overrides.size >= minimumSize && overrides.size <= maximumSize
    readonly property bool customColor: validColor(overrides?.color)
    readonly property string requestedFamily: typeof overrides?.family === "string" ? overrides.family : ""
    readonly property string family: requestedFamily && Qt.fontFamilies().includes(requestedFamily) ? requestedFamily : ""
    readonly property int size: customSize ? overrides.size : defaultSize
    readonly property color color: customColor ? overrides.color : defaultColor
    readonly property int secondarySize: customSize ? Math.round(size * 0.85) : current ? Theme.fontSizeMedium : Theme.fontSizeSmall
    readonly property color secondaryColor: customColor ? color : Theme.surfaceVariantText

    function validColor(value) {
        return typeof value === "string" && /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(value);
    }
}
