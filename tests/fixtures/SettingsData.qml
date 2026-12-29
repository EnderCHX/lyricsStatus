pragma Singleton
import QtQuick
import qs.Services

QtObject {
    property bool audioVisualizerEnabled: false
    readonly property int barWidgetPaddingDefault: 6
    readonly property int barInnerPaddingDefault: 8
    property var primaryBar: null
    function getPrimaryBarConfig() { return primaryBar; }
    function islandPillsFloat(config) { return false; }
    function getPluginSettingsForPlugin(id) { return PluginService.saved; }
    function getPopupTriggerPosition(point, screen, thickness, width) {
        return {x: point.x, y: point.y, width};
    }
}
