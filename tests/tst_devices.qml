import QtQuick
import Quickshell.Services.Pipewire
import qs.Common
import qs.Services

WidgetTest {
    name: "Devices"

    function test_selectSource() {
        compare(sourceButton.iconName, "assistant_device");
        verify(sourceButton.Accessible.name.includes("收听来源"));
        verify(sourceButton.tooltipText.includes(player.identity));
        // Two windows can report the same application identity.
        secondPlayer.identity = player.identity;
        secondPlayer.position = 45;
        const list = openChoices(sourceButton, 2);
        verify(list.itemAtIndex(0).Accessible.selected);
        const other = list.itemAtIndex(1);
        verify(!other.Accessible.selected);
        verify(other.Accessible.name.includes(secondPlayer.trackTitle));
        mouseClick(other);
        verify(!sourceButton.expanded);
        compare(MprisController.selections, 1);
        compare(widget.activePlayer, secondPlayer);
        compare(titleLabel.text, secondPlayer.trackTitle);
        compare(seekbar.value, 0.25);
        compare(buttons[1].iconName, "play_arrow");
        verify(!buttons[2].enabled);
        verify(player.isPlaying && !secondPlayer.isPlaying);
        compare(AudioService.selections, 0);
        const reopened = openChoices(sourceButton, 2);
        verify(reopened.itemAtIndex(1).Accessible.selected);
        mouseClick(reopened.itemAtIndex(1));
        verify(!sourceButton.expanded);
        compare(MprisController.selections, 1);
    }

    function test_selectDevice() {
        PluginService.saved = {showVisualizer: true};
        LyricsService.controller = null;
        popup.width = 290;
        verify(waitForPolish(popup.Window.window));
        const height = popup.height;
        verify(deviceButton.Accessible.name.includes("播放设备"));
        verify(deviceButton.tooltipText.includes(AudioService.output.name));
        compare(deviceButton.iconName, "speaker");
        const list = openChoices(deviceButton, 2);
        verify(list.Accessible.name.includes("当前播放器"));
        compare(AudioService.refs, 1);
        verify(popup.height > height);
        verify(list.itemAtIndex(0).Accessible.selected);
        compare(list.itemAtIndex(1).Accessible.name, headphones.name);
        mouseClick(list.itemAtIndex(1));
        compare(Proc.moves.length, 1);
        compare(Proc.moves[0].command, ["pw-metadata", "-n", "default", "92", "target.object", "782", "Spa:Id"]);
        Proc.moves[0].callback("", 0);
        verify(deviceButton.expanded);
        compare(findChild(widget, "peakMonitor").node, music);
        Pipewire.links.values = [link(browser, headphones), link(music, headphones)];
        verify(!deviceButton.expanded);
        tryCompare(AudioService, "refs", 0);
        tryCompare(popup, "height", height);
        compare(AudioService.selections, 0);
        compare(AudioService.sink, AudioService.output);
        compare(findChild(widget, "peakMonitor").node, music);
        compare(deviceButton.iconName, "headset");
        verify(deviceButton.tooltipText.includes(headphones.name));
        compare(MprisController.selections, 0);
        compare(player.position, 0);
        verify(player.isPlaying);
        const reopened = openChoices(deviceButton, 2);
        verify(reopened.itemAtIndex(1).Accessible.selected);
        mouseClick(reopened.itemAtIndex(1));
        compare(Proc.moves.length, 1);
        compare(AudioService.selections, 0);
        tryCompare(AudioService, "refs", 0);
    }

    function test_audioFollowsPlayer() {
        PluginService.saved = {showVisualizer: true};
        secondPlayer.isPlaying = true;
        const monitor = findChild(widget, "peakMonitor");
        compare(monitor.node, music);
        mouseClick(openChoices(sourceButton, 2).itemAtIndex(1));
        compare(monitor.node, browser);
        compare(deviceButton.current, headphones);
        compare(Proc.moves.length, 0);

        // DMS can also expose application streams in its output list.
        AudioService.outputs = [AudioService.output, browser, headphones];
        const list = openChoices(deviceButton, 2);
        verify(list.itemAtIndex(1).Accessible.selected);
        keyClick(Qt.Key_Up);
        keyClick(Qt.Key_Return);
        compare(Proc.moves.length, 1);
        compare(Proc.moves[0].command, ["pw-metadata", "-n", "default", "94", "target.object", "421", "Spa:Id"]);
        Pipewire.links.values = [link(music, AudioService.output)];
        compare(deviceButton.current, null);
        compare(monitor.node, browser);
        verify(deviceButton.expanded);
        Pipewire.links.values = [link(music, AudioService.output), link(browser, AudioService.output)];
        compare(monitor.node, browser);
        compare(deviceButton.current, AudioService.output);
        verify(!deviceButton.expanded);
        compare(AudioService.selections, 0);
        // An external route change must keep the same stream monitor.
        popup.active = false;
        try {
            Pipewire.links.values = [link(music, AudioService.output), link(browser, headphones)];
            compare(monitor.node, browser);
            compare(Proc.moves.length, 1);
        } finally {
            popup.active = true;
        }
    }

    function test_audioPlayerPid() {
        PluginService.saved = {showVisualizer: true};
        const monitor = findChild(widget, "peakMonitor");
        const one = stream(51, "helper", {"application.process.id": "101"});
        const two = stream(52, "helper", {"application.process.id": "102"});
        Pipewire.nodes.values = [music, one, two];
        Pipewire.links.values = [link(music, AudioService.output), link(one, AudioService.output), link(two, headphones)];
        secondPlayer.identity = player.identity;
        secondPlayer.isPlaying = true;
        player.dbusName = "org.mpris.MediaPlayer2.lab.instance1";
        secondPlayer.dbusName = "org.mpris.MediaPlayer2.lab.instance2";
        DMSService.isConnected = true;
        compare(monitor.node, null);
        MprisController.activePlayer = secondPlayer;
        compare(DMSService.ownerQueries.length, 2);
        const [first, second] = DMSService.ownerQueries;
        compare(first.name, player.dbusName);
        compare(second.name, secondPlayer.dbusName);
        second.callback({result: {values: [102]}});
        compare(monitor.node, two);
        first.callback({result: {values: [101]}});
        compare(monitor.node, two);
        mouseClick(openChoices(deviceButton, 2).itemAtIndex(0));
        compare(Proc.moves[0].command[3], "52");
        Pipewire.links.values = [link(one, AudioService.output), link(two, AudioService.output)];
        verify(!deviceButton.expanded);
        compare(AudioService.selections, 0);
        DMSService.isConnected = false;
        compare(monitor.node, null);
    }

    function test_audioNativeStream() {
        PluginService.saved = {showVisualizer: true};
        const monitor = findChild(widget, "peakMonitor");
        const native = stream(80, "output", {"application.name": "Quaver Astra"});
        player.dbusName = "org.mpris.MediaPlayer2.QuaverAstra";
        Pipewire.nodes.values = [native];
        Pipewire.links.values = [link(native, headphones), link(native, headphones)];
        DMSService.isConnected = true;
        DMSService.ownerQueries[0].callback({result: {values: [123]}});
        compare(monitor.node, native);

        // Some players replace their stream between tracks.
        player.desktopEntry = "org.example.Media.desktop";
        const replacement = stream(81, "new", {"application.id": "org.example.Media"});
        Pipewire.nodes.values = [replacement];
        compare(monitor.node, replacement);
        compare(deviceButton.current, null);
        Pipewire.links.values = [link(replacement, AudioService.output), link(replacement, headphones)];
        compare(monitor.node, replacement);
        compare(deviceButton.current, null);
        Pipewire.links.values = [link(replacement, AudioService.output)];
        compare(monitor.node, replacement);
        compare(deviceButton.current, AudioService.output);
        compare(DMSService.ownerQueries.length, 1);
        compare(Proc.moves.length, 0);
    }

    function test_audioUnknownStream() {
        PluginService.saved = {showVisualizer: true};
        const monitor = findChild(widget, "peakMonitor");
        const notification = stream(88, player.identity, {"media.role": "Notification"});
        const capture = Object.assign(stream(89, player.identity), {isSink: false});
        const unrelated = stream(90, player.identity + "助手");
        Pipewire.nodes.values = [notification, capture, unrelated];
        Pipewire.links.values = [link(notification, AudioService.output), link(capture, AudioService.output),
                                  link(unrelated, headphones)];
        compare(monitor.node, null);
        compare(deviceButton.current, null);
        const list = openChoices(deviceButton, 0);
        mouseClick(list);
        compare(Proc.moves.length, 0);
        const other = stream(93, player.identity);
        Pipewire.nodes.values = [music, other];
        Pipewire.links.values = [link(music, AudioService.output), link(other, headphones)];
        compare(list.count, 0);
        compare(monitor.node, null);
        Pipewire.links.values = [link(music, AudioService.output, PwLinkState.Paused), link(other, headphones)];
        tryCompare(list, "count", 2);
        compare(monitor.node, other);
        player.isPlaying = false;
        compare(monitor.node, null);
        compare(list.count, 0);
        Pipewire.nodes.values = [music];
        tryCompare(list, "count", 2);
        compare(deviceButton.current, AudioService.output);
        keyClick(Qt.Key_Escape);
        compare(AudioService.selections, 0);
    }

    function test_audioTrackMatch() {
        const named = stream(96, player.identity, {"media.name": player.trackTitle});
        Pipewire.nodes.values = [music, named];
        Pipewire.links.values = [link(music, AudioService.output), link(named, headphones)];
        PluginService.saved = {showVisualizer: true};
        const monitor = findChild(widget, "peakMonitor");
        compare(monitor.node, named);
        const list = openChoices(deviceButton, 2);
        mouseClick(list.itemAtIndex(0));
        compare(Proc.moves[0].command[3], "96");
        // The selected stream vanishes while the request is in flight.
        Pipewire.nodes.values = [music];
        Pipewire.links.values = [link(music, AudioService.output)];
        Proc.moves[0].callback("", 0);
        verify(deviceButton.expanded);
        verify(list.Accessible.name.includes("失败"));
        compare(monitor.node, music);
        compare(Proc.moves.length, 1);
        compare(AudioService.selections, 0);
        keyClick(Qt.Key_Escape);
    }

    function test_deviceSwitchFailure() {
        PluginService.saved = {showVisualizer: true};
        const monitor = findChild(widget, "peakMonitor");
        const list = openChoices(deviceButton, 2);
        mouseClick(list.itemAtIndex(1));
        mouseClick(list.itemAtIndex(1));
        compare(Proc.moves.length, 1);
        Proc.moves[0].callback("", 1);
        verify(list.Accessible.name.includes("失败"));
        verify(list.itemAtIndex(0).Accessible.selected);
        compare(monitor.node, music);
        mouseClick(list.itemAtIndex(1));
        compare(Proc.moves.length, 2);
        Proc.moves[1].callback("", 0);
        // A successful command with no new link isn't a successful switch.
        tryVerify(() => list.Accessible.name.includes("失败"), 3200);
        compare(deviceButton.current, AudioService.output);
        compare(monitor.node, music);
        mouseClick(list.itemAtIndex(1));
        compare(Proc.moves.length, 3);
        Pipewire.links.values = [link(music, headphones)];
        verify(!deviceButton.expanded);
        compare(monitor.node, music);
        compare(deviceButton.current, headphones);
        compare(AudioService.selections, 0);
    }

    function test_deviceStreamChangesDuringPress() {
        Pipewire.links.values = [link(music, AudioService.output), link(browser, AudioService.output)];
        const list = openChoices(deviceButton, 2);
        mousePress(list.itemAtIndex(1));
        MprisController.activePlayer = secondPlayer;
        mouseRelease(list, 20, list.height - 10);
        compare(Proc.moves.length, 0);
        compare(AudioService.selections, 0);
        if (deviceButton.expanded)
            keyClick(Qt.Key_Escape);
    }

    function test_deviceReconnect() {
        const idle = stream(59, player.identity);
        const paused = link(idle, AudioService.output, PwLinkState.Paused);
        Pipewire.nodes.values = [music, idle];
        Pipewire.links.values = [paused, link(music, AudioService.output)];
        PluginService.saved = {showVisualizer: true};
        const monitor = findChild(widget, "peakMonitor");
        const list = openChoices(deviceButton, 2);
        mouseClick(list.itemAtIndex(1));
        compare(Proc.moves[0].command[3], "92");
        Pipewire.links.values = [paused];
        compare(monitor.node, null);
        verify(list.Accessible.name.includes("正在切换"));
        Pipewire.links.values = [paused, link(music, headphones)];
        compare(monitor.node, music);
        compare(deviceButton.current, headphones);
        verify(!deviceButton.expanded);

        const reopened = openChoices(deviceButton, 2);
        mouseClick(reopened.itemAtIndex(0));
        AudioService.outputs = [headphones];
        tryVerify(() => reopened.Accessible.name.includes("失败"));
        compare(monitor.node, music);
        compare(deviceButton.current, headphones);
        compare(AudioService.selections, 0);
        keyClick(Qt.Key_Escape);
    }
}
