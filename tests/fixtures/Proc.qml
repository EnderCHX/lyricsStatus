pragma Singleton
import QtQuick

QtObject {
    property var moves: []

    function runCommand(id, command, callback, debounceMs, timeoutMs, owner) {
        if (command[0] !== "pw-metadata" || command[4] !== "target.object" || !owner)
            throw new Error("Unexpected command");
        moves.push({command, callback});
    }
}
