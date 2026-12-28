import QtQuick

Column {
    property string pluginId
    property var pluginService: ({})
    property var saved: ({})
    function saveValue(key, value) { saved = Object.assign({}, saved, {[key]: value}); }
    function loadValue(key, fallback) { return saved[key] ?? fallback; }
}
