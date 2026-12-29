pragma Singleton
import QtQuick
import qs.Services

QtObject {
    property bool audioVisualizerEnabled: false
    readonly property int barWidgetPaddingDefault: 6
    function islandPillsFloat(config) { return false; }
    function getPluginSettingsForPlugin(id) { return PluginService.saved; }
    function getPopupTriggerPosition(point, screen, thickness, width) {
        return {x: point.x, y: point.y, width};
    }
}
