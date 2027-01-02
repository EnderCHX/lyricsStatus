import QtQuick
import Quickshell.Services.Pipewire
import qs.Common
import qs.Services

WidgetTest {
    name: "Playback"

    function test_choiceUpdates() {
        secondPlayer.stopped = true;
        const players = openChoices(sourceButton, 1);
        compare(players.itemAtIndex(0).modelData, player);
        secondPlayer.stopped = false;
        tryCompare(players, "count", 2);
        MprisController.activePlayer = secondPlayer;
        secondPlayer.stopped = true;
        tryCompare(players, "count", 2);
        verify(waitForPolish(popup.Window.window));
        verify(players.itemAtIndex(1).Accessible.selected);
        MprisController.activePlayer = null;
        MprisController.availablePlayers = [];
        tryCompare(players, "count", 0);
        mouseClick(players);
        compare(MprisController.selections, 0);
        AudioService.sink = null;
        AudioService.pipewireReady = false;
        const outputs = openChoices(deviceButton, 0);
        verify(!sourceButton.expanded);
        AudioService.pipewireReady = true;
        compare(outputs.count, 0);
        MprisController.activePlayer = player;
        MprisController.availablePlayers = [player];
        tryCompare(outputs, "count", 2);
        verify(waitForPolish(popup.Window.window));
        // Unplug the pressed device before release.
        mousePress(outputs.itemAtIndex(1));
        AudioService.outputs = [AudioService.output];
        tryCompare(outputs, "count", 1);
        mouseRelease(outputs, 20, outputs.height + 15);
        compare(AudioService.selections, 0);
        verify(waitForPolish(popup.Window.window));
        mouseClick(outputs.itemAtIndex(0));
        compare(AudioService.sink, null);
        compare(AudioService.selections, 0);
        compare(Proc.moves.length, 0);
        tryCompare(AudioService, "refs", 0);
    }

    function test_choiceKeyboard() {
        sourceButton.forceActiveFocus();
        keyClick(Qt.Key_Return);
        verify(sourceButton.expanded);
        verify(waitForPolish(popup.Window.window));
        const list = findChild(popup.item, "playbackChoices");
        keyClick(Qt.Key_Down);
        compare(list.currentIndex, 1);
        verify(list.currentItem.activeFocus && list.currentItem.border.width > 0);
        compare(widget.activePlayer, player);
        keyClick(Qt.Key_Return);
        compare(widget.activePlayer, secondPlayer);
        verify(!sourceButton.expanded && sourceButton.activeFocus);
        deviceButton.forceActiveFocus();
        keyClick(Qt.Key_Space);
        verify(deviceButton.expanded);
        keyClick(Qt.Key_Escape);
        verify(!deviceButton.expanded && deviceButton.activeFocus);
        compare(AudioService.selections, 0);
        tryCompare(AudioService, "refs", 0);
    }

    function test_choiceEscapeInPopout() {
        widget.parentScreen = {height: 900, y: 0};
        mouseClick(widget);
        const dialog = PopoutManager.current;
        try {
            verify(waitForPolish(popup.Window.window));
            const panel = dialog.item.children[0].children[0].item.children[1];
            const controls = panel.children[0].children[2].children;
            mouseClick(controls[4]);
            verify(controls[4].expanded);
            controls[2].forceActiveFocus();
            keyClick(Qt.Key_Escape);
            verify(dialog.shouldBeVisible && !controls[4].expanded);
            tryCompare(AudioService, "refs", 0);
            keyClick(Qt.Key_Escape);
            verify(!dialog.shouldBeVisible);
        } finally {
            dialog.close();
        }
    }

    function test_choiceScroll() {
        popup.width = 290;
        const outputs = Array.from({length: 12}, (_, i) => createTemporaryObject(
            outputFactory, widget, {name: "测试播放设备名称很长很长很长很长很长 " + i,
                                    properties: {"object.serial": String(900 + i)}}));
        AudioService.outputs = outputs;
        Pipewire.links.values = [link(music, outputs[11])];
        const list = openChoices(deviceButton, outputs.length);
        verify(list.contentHeight > list.height);
        tryVerify(() => list.atYEnd);
        compare(list.currentIndex, 11);
        verify(list.currentItem.Accessible.selected);
        compare(list.currentItem.tooltipText, outputs[11].name);
        mouseWheel(list, 40, 30, 0, 1200);
        tryVerify(() => list.atYBeginning && !list.moving);
        mouseClick(list.itemAtIndex(0));
        compare(Proc.moves.length, 1);
        compare(Proc.moves[0].command[5], "900");
        Pipewire.links.values = [link(music, outputs[0])];
        compare(AudioService.sink, AudioService.output);
        compare(AudioService.selections, 0);
        verify(!deviceButton.expanded);
        Pipewire.links.values = [link(music, AudioService.output)];
        AudioService.outputs = [AudioService.output, headphones];
    }

    function test_choiceDismissal() {
        loadTimedLyrics(Array.from({length: 40}, (_, i) => ({t: i * 2, x: "测试行 " + i})));
        const height = popup.height;
        openChoices(deviceButton, 2);
        compare(popup.height, height);
        mouseClick(view, 10, view.height - 40);
        verify(!deviceButton.expanded);
        compare(player.position, 0);
        openChoices(sourceButton, 2);
        mouseClick(sourceButton);
        verify(!sourceButton.expanded);
        openChoices(deviceButton, 2);
        popup.item.parentPopout = {shouldBeVisible: false};
        popup.item.parentPopout = null;
        verify(!deviceButton.expanded);
        tryCompare(AudioService, "refs", 0);
        openChoices(deviceButton, 2);
        popup.active = false;
        try {
            tryCompare(AudioService, "refs", 0);
            compare(AudioService.selections, 0);
            compare(MprisController.selections, 0);
        } finally {
            popup.active = true;
        }
    }

    function test_controls_data() {
        return Array.from({length: 8}, (_, mask) => ({
            tag: "flags_" + mask, previous: !!(mask & 1), play: !!(mask & 2), next: !!(mask & 4)
        }));
    }

    function test_controls(data) {
        player.canGoPrevious = data.previous;
        player.canTogglePlaying = data.play;
        player.canGoNext = data.next;
        const flags = [data.previous, data.play, data.next];
        const labels = ["上一首", "暂停", "下一首"];
        const icons = ["skip_previous", "pause", "skip_next"];
        compare(buttons.length, 3);
        for (let i = 0; i < buttons.length; ++i) {
            compare(buttons[i].enabled, flags[i]);
            compare(buttons[i].Accessible.name, labels[i]);
            compare(buttons[i].iconName, icons[i]);
            mouseClick(buttons[i]);
            if (i === 0)
                compare(player.skipped, data.previous ? -1 : 0);
        }
        compare(player.skipped, Number(data.next) - Number(data.previous));
        compare(player.isPlaying, !data.play);
        compare(buttons[1].Accessible.name, data.play ? "播放" : "暂停");
        compare(buttons[1].iconName, data.play ? "play_arrow" : "pause");
    }

    function test_switchPlayer() {
        MprisController.activePlayer = secondPlayer;
        compare(buttons[1].iconName, "play_arrow");
        verify(!buttons[2].enabled);
        compare(titleLabel.text, secondPlayer.trackTitle);
        compare(artistLabel.text, secondPlayer.trackArtist);
        mouseClick(buttons[0]);
        compare(secondPlayer.skipped, -1);
        compare(player.skipped, 0);
        buttons[1].forceActiveFocus();
        keyClick(Qt.Key_Return);
        compare(secondPlayer.isPlaying, true);
        compare(buttons[1].iconName, "pause");
        secondPlayer.isPlaying = false;
        compare(buttons[1].iconName, "play_arrow");
    }

    function test_noPlayer() {
        MprisController.activePlayer = null;
        verify(!buttons[0].enabled && !buttons[1].enabled && !buttons[2].enabled);
        verify(!widget.bar.shouldDisplay);
        compare(LyricsService.refs, 0);
        MprisController.activePlayer = player;
        verify(buttons[0].enabled && buttons[1].enabled && buttons[2].enabled);
        compare(LyricsService.refs, 1);
    }

    function test_pauseAndResume() {
        mouseClick(buttons[1]);
        verify(widget.bar.shouldDisplay);
        compare(LyricsService.refs, 1);
        PluginService.saved = {onlyWhenPlaying: true};
        verify(!widget.bar.shouldDisplay);
        compare(LyricsService.refs, 0);
        mouseClick(buttons[1]);
        verify(widget.bar.shouldDisplay);
        compare(LyricsService.refs, 1);
    }
}
