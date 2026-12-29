import QtQuick
import Quickshell.Io

// Keep the request pending until the test supplies a response, including late exits.
QtObject {
    id: root

    property var command: []
    property bool running: false
    property var stdout: null
    property bool stdinEnabled: false
    property string input: ""
    signal started()
    signal exited(int exitCode, var exitStatus)

    onRunningChanged: {
        if (running) {
            ProcessLog.starts++;
            ProcessLog.current = root;
            if (ProcessLog.failToStart)
                running = false;
            else
                started();
        } else if (ProcessLog.current === root) {
            ProcessLog.current = null;
        }
    }

    function write(text) {
        if (!running || !stdinEnabled)
            throw new Error("stdin is closed");
        input += text;
    }

    function finish(payload, exitCode = 0) {
        stdout.text = payload;
        stdout.streamFinished();
        running = false;
        exited(exitCode, 0);
    }
}
