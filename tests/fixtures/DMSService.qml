pragma Singleton
import QtQuick

QtObject {
    readonly property var capabilities: ["lyrics"]
    property bool isConnected: false
    property var reads: []

    function dbusGetProperty(bus, name, path, iface, propertyName, callback) {
        if (bus !== "session" || path !== "/org/mpris/MediaPlayer2"
                || iface !== "org.mpris.MediaPlayer2.Player" || propertyName !== "Position")
            throw new Error("Unexpected D-Bus read");
        reads.push({name, callback});
    }
}
