import QtQuick

// The real DDropdown opens a Quickshell Wayland popup, unavailable offscreen.
Item {
    property string text
    property string currentValue
    property var options
    property bool enableFuzzySearch
    property bool clampMenuWidth
    property int dropdownWidth
    property var transientSurfaceTracker
    signal valueChanged(string value)
    implicitHeight: 44

    function commitOption(value) {
        if (!options.includes(value))
            throw new Error("Unknown option: " + value);
        currentValue = value;
        valueChanged(value);
    }
}
