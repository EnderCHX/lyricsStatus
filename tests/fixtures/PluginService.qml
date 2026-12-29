pragma Singleton
import QtQuick

QtObject {
    property var saved: ({})
    property int writes: 0
    signal pluginDataChanged(string pluginId)

    onSavedChanged: pluginDataChanged("lyricsStatus")

    function getPluginVariants(id) { return []; }

    function pluginComponentUrl(id, url) {
        return url + "?revision=2";
    }

    function loadPluginData(id, key, fallback) {
        return saved[key] ?? fallback;
    }

    function savePluginData(id, key, value) {
        if (id !== "lyricsStatus")
            throw new Error("Wrong plugin ID");
        writes++;
        saved = Object.assign({}, saved, {[key]: value});
    }
}
