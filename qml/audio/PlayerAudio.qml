pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Pipewire
import qs.Services

// Match the active MPRIS player to a PipeWire stream for both the popout
// and the bar, and follow its actual links as they change.
PwObjectTracker {
    id: playerAudio
    required property var activePlayer
    required property bool visualize
    readonly property string trackTitle: activePlayer?.trackTitle ?? ""
    property int popouts: 0

    readonly property WaveformMonitor monitor: WaveformMonitor {
        enabled: playerAudio.visualize && !!playerAudio.stream
        node: enabled ? playerAudio.stream : null
    }
    onActivePlayerChanged: monitor.reset()
    onTrackTitleChanged: monitor.reset()

    readonly property var player: (popouts || visualize) && AudioService.pipewireReady ? activePlayer : null
    readonly property var ownerQuery: player?.dbusName && DMSService.isConnected
        ? {name: player.dbusName} : null
    property int pid: 0

    onOwnerQueryChanged: {
        const query = ownerQuery;
        pid = query ? -1 : 0;
        if (!query)
            return;
        DMSService.dbusCall("session", "org.freedesktop.DBus", "/org/freedesktop/DBus",
            "org.freedesktop.DBus", "GetConnectionUnixProcessID", [query.name], response => {
                if (!playerAudio || query !== ownerQuery)
                    return;
                const value = response?.result?.values?.[0];
                pid = Number.isInteger(value) && value > 0 ? value : 0;
            });
    }

    function appKey(value) {
        return String(value || "").toLowerCase().replace(/\.desktop$/, "").replace(/[\s_-]/g, "");
    }

    function matchesApp(node, candidate) {
        const props = node.properties;
        const keys = [candidate.identity, candidate.desktopEntry, candidate.dbusName?.split(".")[3]].map(appKey).filter(Boolean);
        return [props["application.id"], props["application.process.binary"], props["application.name"], node.name]
            .some(value => value && keys.includes(appKey(value)));
    }

    readonly property var candidates: {
        if (!player || pid < 0)
            return [];
        const streams = Pipewire.nodes.values.filter(node => node?.audio && node.isStream && node.isSink
            && !["Notification", "Event", "System"].includes(node.properties["media.role"]));
        const owned = streams.filter(node => pid > 0 && Number(node.properties["application.process.id"]) === pid);
        if (owned.length)
            return owned;
        // Native PipeWire clients may only publish a PID on the client,
        // and browsers often play through a separate audio process.
        return streams.filter(node => matchesApp(node, player) && !MprisController.availablePlayers.some(
            other => other && other !== player && matchesApp(node, other)));
    }
    readonly property var links: candidates.length ? Pipewire.links.values.filter(link =>
        candidates.includes(link?.source) && link.target?.audio && link.target.isSink && !link.target.isStream) : []
    objects: links

    readonly property var stream: {
        if (candidates.length <= 1)
            return candidates[0] ?? null;
        const named = candidates.filter(node => trackTitle && node.properties["media.name"] === trackTitle);
        if (named.length === 1)
            return named[0];
        const live = candidates.filter(node => links.some(link => link.source === node && link.state === PwLinkState.Active));
        return player?.isPlaying && live.length === 1 ? live[0] : null;
    }
    readonly property var sink: {
        if (!stream)
            return null;
        const outputs = links.filter(link => link.source === stream && link.state !== PwLinkState.Error);
        // Stereo links share a target. Don't guess during a split route.
        const target = outputs[0]?.target ?? null;
        return outputs.every(link => link.target === target) ? target : null;
    }
}
