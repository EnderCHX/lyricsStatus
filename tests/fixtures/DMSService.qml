pragma Singleton
import QtQuick

QtObject {
    readonly property var capabilities: ["lyrics"]
    property bool isConnected: false
    property var reads: []
    property var ownerQueries: []

    function dbusCall(bus, name, path, iface, method, args, callback) {
        if (bus !== "session" || name !== "org.freedesktop.DBus" || path !== "/org/freedesktop/DBus"
                || iface !== name || method !== "GetConnectionUnixProcessID" || args.length !== 1)
            throw new Error("Unexpected D-Bus call");
        ownerQueries.push({name: args[0], callback});
    }

    function dbusGetProperty(bus, name, path, iface, propertyName, callback) {
        if (bus !== "session" || path !== "/org/mpris/MediaPlayer2"
                || iface !== "org.mpris.MediaPlayer2.Player" || propertyName !== "Position")
            throw new Error("Unexpected D-Bus read");
        reads.push({name, callback});
    }
}
