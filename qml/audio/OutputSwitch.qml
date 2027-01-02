pragma ComponentBehavior: Bound

import QtQuick
import qs.Common

// One request belongs to the open picker. Closing it also drops the timeout
// and any late reply, without retaining the picker or changing the default sink.
QtObject {
    id: route
    required property PlayerAudio audio
    required property var outputs
    property var pending: null
    property bool failed: false
    signal moved()

    function moveStream(target) {
        const stream = audio.stream;
        const serial = target.properties?.["object.serial"];
        if (!Number.isInteger(stream?.id) || stream.id <= 0 || !/^[1-9]\d*$/.test(serial)) {
            failed = true;
            return;
        }
        // WirePlumber takes the stream's node id but the sink's object serial.
        // Only a new PipeWire link confirms that the move actually took effect.
        const request = {stream, target};
        pending = request;
        failed = false;
        moveTimeout.restart();
        Proc.runCommand("", ["pw-metadata", "-n", "default", String(stream.id), "target.object", String(serial), "Spa:Id"],
            (output, code) => {
                if (route && pending === request && code !== 0)
                    moveFailed();
            }, 0, moveTimeout.interval, route);
    }

    function moveFailed() {
        moveTimeout.stop();
        pending = null;
        failed = true;
    }

    readonly property Timer moveTimeout: Timer {
        interval: 2500
        onTriggered: route.moveFailed()
    }

    onOutputsChanged: {
        if (pending && !outputs.includes(pending.target))
            moveFailed();
    }

    readonly property Connections linkEvents: Connections {
        target: route.audio
        enabled: !!route.pending
        function onSinkChanged() {
            if (route.audio.sink && route.audio.stream === route.pending.stream && route.audio.sink === route.pending.target)
                route.moved();
        }
        function onCandidatesChanged() {
            // Active links can briefly disappear while WirePlumber reconnects.
            if (!route.audio.candidates.includes(route.pending.stream))
                route.moveFailed();
        }
    }
}
