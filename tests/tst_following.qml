import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

WidgetTest {
    name: "Following"

    function test_scrollTimedLyrics() {
        loadTimedLyrics(Array.from({length: 60}, (_, i) => ({t: 1 + i * 2, x: "测试行 " + i})));
        const before = view.contentY;
        const start = view.itemAtIndex(3);
        mouseDrag(start, 40, 8, 0, -120, Qt.LeftButton, Qt.NoModifier, 10);
        verify(view.contentY > before);
        verify(view.browsing);
        compare(player.position, 0);
        view.cancelFlick();
        view.positionViewAtEnd();
        verify(waitForPolish(popup.Window.window));
        mouseClick(view.itemAtIndex(59));
        compare(player.position, 119);
        verify(!view.browsing);
    }

    function test_followIntro() {
        player.isPlaying = false;
        const controller = loadTimedLyrics(Array.from({length: 40}, (_, i) => ({t: 10 + i * 3, x: "前奏 " + i})));
        compare(controller.activeIndex, -1);
        tryVerify(firstAtTop);
        for (const index of [0, 1, 2]) {
            verify(controller.seekToLine(index));
            verify(waitForPolish(popup.Window.window));
            verify(view.itemAtIndex(index).highlighted);
            verify(firstAtTop());
        }
        verify(controller.seekToLine(12));
        tryVerify(() => centered(12));
        verify(controller.seekToTime(0));
        tryVerify(() => controller.activeIndex === -1 && firstAtTop());
    }

    function test_followPlayback() {
        player.isPlaying = false;
        const controller = loadTimedLyrics(Array.from({length: 80}, (_, i) => ({
            t: i === 33 ? 64.65 : i * 2, x: "测试行 " + i
        })));
        tryVerify(firstAtTop);
        verify(controller.seekToLine(32));
        tryVerify(() => centered(32));
        compare(view.itemAtIndex(32).children[0].font.pixelSize, Theme.fontSizeLarge);
        compare(view.itemAtIndex(31).children[0].font.pixelSize, Theme.fontSizeMedium);
        const start = view.contentY;
        player.isPlaying = true;
        tryCompare(widget.session, "activeLine", 33);
        player.isPlaying = false;
        tryVerify(() => view.contentY > start && !centered(33));
        tryVerify(() => centered(33));
        verify(!view.browsing && !followButton.visible);
        compare(player.playCalls, 0);
        verify(controller.seekToLine(79));
        tryVerify(() => centered(79));
        verify(controller.seekToLine(0));
        tryVerify(firstAtTop);
        verify(view.itemAtIndex(0).highlighted);
        popup.active = false;
        try {
            verify(controller.seekToLine(48));
        } finally {
            popup.active = true;
        }
        tryVerify(() => centered(48));
    }

    function test_centerInPopout() {
        player.isPlaying = false;
        widget.parentScreen = {height: 900, y: 0};
        PluginService.saved = {currentLyricStyle: {size: 18}};
        const controller = loadTimedLyrics(Array.from({length: 40}, (_, i) => ({t: i * 3, x: "定位 " + i})));
        verify(controller.seekToLine(20));
        mouseClick(widget);
        const dialog = PopoutManager.current;
        const oldSize = Theme.fontSizeLarge;
        try {
            // Measure from the outer PluginPopout, including its padding and the full playback header.
            const panel = dialog.item.children[0].children[0].item.children[1];
            const list = panel.children[panel.children.length - 1];
            const atCenter = index => {
                const row = list.itemAtIndex(index);
                return !!row && row.highlighted
                    && Math.abs(row.mapToItem(dialog.item, 0, row.height / 2).y - dialog.popupHeight / 2) <= 1;
            };
            tryVerify(() => atCenter(20));
            const y = list.y;
            // Reflow the controls without changing the width of the list or the active lyric.
            Theme.fontSizeLarge = 30;
            tryVerify(() => list.y > y && atCenter(20));
            verify(controller.seekToLine(39));
            tryVerify(() => atCenter(39));
            verify(list.contentY + list.height <= list.originY + list.contentHeight + list.bottomMargin + 1);
        } finally {
            Theme.fontSizeLarge = oldSize;
            dialog.close();
        }
    }

    function test_popupMotion() {
        const lines = Array.from({length: 40}, (_, i) => ({t: i === 3 ? 4.25 : 2 * i, x: "滚动 " + i}));
        const controller = loadTimedLyrics(lines);
        tryVerify(firstAtTop);
        verify(view.moveDuration(2) < view.moveDuration(1));
        const start = view.contentY;
        player.position = controller.lines[1].t;
        tryVerify(() => view.focusProgress > 0 && view.focusProgress < 1);
        compare(view.contentY, start);
        const current = view.itemAtIndex(1);
        verify(current.scale < 1 && current.opacity < 1);
        Theme.reduceMotion = true;
        tryVerify(firstAtTop, 100);
        verify(current.highlighted);
        compare(current.scale, 1);
        compare(current.opacity, 1);
        Theme.reduceMotion = false;
        player.position = controller.lines[18].t;
        tryVerify(() => centered(18), 150);
        const edge = Array.from(view.contentItem.children).find(row => row.lineIndex >= 0
            && row.y < view.contentY + 30 && row.y + row.height > view.contentY);
        verify(!!edge && edge.opacity < 1);
        mousePress(view.itemAtIndex(18), 12, 8);
        compare(edge.opacity, 1);
        mouseRelease(view.itemAtIndex(18), 12, 8);
    }

    function test_popupReflowDuringMotion() {
        player.canSeek = false;
        PluginService.saved = {currentLyricStyle: {size: 22}};
        const controller = loadTimedLyrics(Array.from({length: 30}, (_, i) => ({
            t: i * 5, x: i === 13 ? "换行测试".repeat(5) : "短句 " + i
        })));
        player.position = controller.lines[12].t;
        tryVerify(() => centered(12));
        for (const index of [13, 14]) {
            const row = view.itemAtIndex(index);
            const centerY = () => row.mapToItem(popup, 0, row.height / 2).y;
            const before = centerY();
            player.position = controller.lines[index].t;
            tryVerify(() => view.focusProgress > 0 && view.focusProgress < 0.8);
            compare(row.children[0].lineCount, index === 13 ? 2 : 1);
            // The line should advance from its old position even when the preceding row loses a line.
            fuzzyCompare(centerY(), before + (popup.height / 2 - before) * view.focusProgress, 2);
            mousePress(row, 12, 8);
            const held = centerY();
            wait(100);
            fuzzyCompare(centerY(), held, 0.5);
            mouseRelease(row, 12, 8);
            tryVerify(() => centered(index) && view.focusProgress === 1);
        }
    }

    function test_browseAndReturn() {
        player.isPlaying = false;
        const controller = loadTimedLyrics(Array.from({length: 80}, (_, i) => ({t: i * 2, x: "浏览 " + i})));
        verify(controller.seekToLine(24));
        tryVerify(() => centered(24));
        const labelWidth = trackInfo.width;
        const playPosition = buttons[1].mapToItem(popup, 0, 0);
        mouseWheel(view, 40, 90, 0, -360);
        tryVerify(() => view.browsing && !view.moving);
        const position = view.contentY;
        verify(followButton.visible);
        compare(followButton.Accessible.name, "回到当前歌词");
        compare(followButton.mapToItem(header, 0, 0), artworkSlot.mapToItem(header, 0, 0));
        compare(trackInfo.width, labelWidth);
        compare(buttons[1].mapToItem(popup, 0, 0), playPosition);
        verify(controller.seekToLine(36));
        wait(400);
        compare(view.contentY, position);
        mouseClick(followButton);
        tryVerify(() => centered(36));
        verify(!view.browsing && !followButton.visible);
        compare(player.position, 72);
        compare(player.playCalls, 0);
        mouseWheel(view, 40, 90, 0, 360);
        tryVerify(() => view.browsing && !view.moving);
        tryVerify(() => !view.browsing && centered(36), 5000);
    }

    function test_followWrappedTranslations() {
        player.isPlaying = false;
        popup.width = 290;
        const controller = loadTimedLyrics(Array.from({length: 64}, (_, i) => ({
            t: i * 2, x: i === 32 ? "Wrapped line" : "短句 " + i
        })));
        verify(controller.seekToLine(32));
        tryVerify(() => centered(32));
        const before = view.itemAtIndex(32).height;
        PluginService.saved = {translateLyrics: true, lyricAlignment: "right"};
        expectRequest("Wrapped line").finish(JSON.stringify([[["需要自动换行的测试文本".repeat(5)]]]));
        tryVerify(() => view.itemAtIndex(32)?.height > before * 2 && centered(32));
        popup.width = 388;
        verify(waitForPolish(popup.Window.window));
        tryVerify(() => centered(32));
        player.position = controller.lines[33].t;
        wait(80);
        player.position = controller.lines[30].t;
        tryVerify(() => centered(30));
        compare(ProcessLog.starts, 1);
    }

    function test_scrollSourceChanges() {
        Theme.reduceMotion = true;
        player.isPlaying = false;
        const lines = Array.from({length: 60}, (_, i) => ({t: i * 2, x: "歌词 " + i}));
        const controller = loadTimedLyrics(lines);
        player.position = controller.lines[20].t;
        tryVerify(() => centered(20));
        player.position = controller.lines[21].t;
        tryVerify(() => centered(21), 100);
        mouseWheel(view, 40, 90, 0, -240);
        tryVerify(() => view.browsing);
        LyricsService.controller = {synced: false, plainLines: lines.map(line => line.x)};
        tryVerify(() => view.atYBeginning && !view.browsing && !followButton.visible);
        // Let the replacement delegates settle before starting a new wheel gesture.
        verify(waitForPolish(popup.Window.window));
        mouseWheel(view, 40, 90, 0, -240);
        tryVerify(() => !view.moving && view.contentY > view.originY);
        verify(!view.browsing && !followButton.visible);
        player.position = lines[40].t;
        LyricsService.controller = {player, synced: true, lines};
        tryVerify(() => centered(40));
    }
}
