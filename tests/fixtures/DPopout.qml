import QtQuick

// Load the real PluginPopout content inside the test window.
Loader {
    property string layerNamespace
    property real popupWidth
    property real popupHeight
    property var screen
    property Component content
    property bool shouldBeVisible
    property var trigger
    readonly property QtObject transientSurfaceTracker: QtObject {
        function unregister(surface) {}
    }
    signal backgroundClicked()

    y: 80
    z: 1
    width: popupWidth
    active: shouldBeVisible
    sourceComponent: content

    function setTriggerPosition(x, y, width, section, targetScreen, position, thickness, spacing, config, source) {
        screen = targetScreen;
        trigger = {x, y, width, section, position, thickness, spacing, config, source};
    }

    function close() { shouldBeVisible = false; }
}
