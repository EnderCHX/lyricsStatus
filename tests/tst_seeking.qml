import QtQuick
import qs.Common
import qs.Services

WidgetTest {
    name: "Seeking"

    function test_playFromLine() {
        const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 15.25, x: "重复句"}, {t: 71.5, x: "重复句"}]);
        const last = view.itemAtIndex(2);
        mouseMove(last, 10, 8);
        tryCompare(last, "color", Theme.onSurface_12);
        verify(!last.children[0].font.underline);
        mouseClick(last);
        compare(player.position, 71.5);
        compare(controller.activeIndex, 2);
        compare(player.playCalls, 0);
        player.isPlaying = false;
        mouseClick(view.itemAtIndex(1));
        compare(player.position, 15.25);
        compare(controller.activeIndex, 1);
        compare(player.playCalls, 1);
        verify(player.isPlaying);
        player.position = 18;
        mouseClick(view.itemAtIndex(controller.activeIndex));
        compare(player.position, 15.25);
        mouseClick(view.itemAtIndex(0));
        compare(player.position, 0.1); // DMS clamps a zero timestamp to the start.
        compare(player.playCalls, 1);
    }

    function test_hoverBilingualLine() {
        player.isPlaying = false;
        PluginService.saved = {translateLyrics: true, upcomingLyricStyle: {color: "#abcdef"}};
        const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 15, x: "Example"}]);
        expectRequest("Example").finish('[[["第二句"]]]');
        verify(waitForPolish(popup.Window.window));
        const current = view.itemAtIndex(0);
        const next = view.itemAtIndex(1);
        const height = next.height;
        checkPopupLine(next, "第二句", "Example");
        for (const label of next.children) {
            mouseMove(label, 10, 5);
            tryCompare(next, "color", Theme.onSurface_12);
            compare(label.color, Qt.color("#abcdef"));
            verify(!label.font.underline);
            compare(next.height, height);
            compare(controller.activeIndex, 0);
        }
        mouseMove(current, 10, 5);
        tryCompare(current, "color", Theme.onSurface_12);
        compare(next.color.a, 0);
        player.canSeek = false;
        tryCompare(current.color, "a", 0);
        mouseMove(next, 10, 5);
        compare(next.color.a, 0);
    }

    function test_seekbarProgress() {
        compare(seekbar.Accessible.name, "播放进度");
        compare(seekbar.Accessible.role, Accessible.Slider);
        compare(seekbar.value, 0);
        player.position = 45;
        compare(seekbar.value, 0.25);
        player.isPlaying = false;
        player.length = 90;
        // The clock can advance a few milliseconds between the seek and pause.
        fuzzyCompare(seekbar.value * 90, 45, 0.02);
        for (const width of [388, 290]) {
            popup.width = width;
            verify(waitForPolish(popup.Window.window));
            compare(progress.y, header.y + header.height);
            compare(view.y, progress.y + progress.height);
            compare(seekbar.width, view.width);
            verify(seekbar.height >= 20);
            insideCover(seekbar);
        }
        player.position = 110;
        compare(seekbar.value, 1);
        player.position = -1;
        compare(seekbar.value, 0);
    }

    function test_seekbarDrag_data() {
        return [{tag: "flat", wave: false}, {tag: "wave", wave: true}];
    }

    function test_seekbarDrag(data) {
        MediaOptions.waveProgress = data.wave;
        player.isPlaying = false;
        const controller = loadTimedLyrics(Array.from({length: 90}, (_, i) => ({t: i * 2, x: "测试行 " + i})));
        verify(controller.seekToLine(15));
        tryVerify(() => centered(15));
        fuzzyCompare(seekbar.value, 1 / 6, 0.001);
        mouseWheel(view, 30, 90, 0, -360);
        tryVerify(() => view.browsing && !view.moving);
        const preview = findChild(seekbar, "seekTime");
        const height = popup.height;
        const x = Math.round(progress.width * 0.75);
        const y = progress.height + 25;
        mousePress(progress, progress.width / 2, 2);
        verify(seekbar.isSeeking && preview.visible);
        compare(preview.text, "1:30 / 3:00");
        mouseMove(progress, x, y, 10, Qt.LeftButton);
        const target = seekbar.value * player.length;
        fuzzyCompare(target, 135, 2);
        verify(view.browsing && !view.moving);
        compare(player.position, 30);
        compare(controller.activeIndex, 15);
        compare(popup.height, height);
        mouseRelease(progress, x, y);
        verify(!seekbar.isSeeking && !preview.visible && !view.browsing);
        fuzzyCompare(player.position, target, 0.01);
        const index = Math.floor(target / 2);
        tryVerify(() => centered(index));
        compare(widget.session.lyricLine, "测试行 " + index);
        verify(!player.isPlaying);
        compare(player.playCalls, 0);
        tryCompare(seekbar, "committedSeekRatio", -1);
        verify(controller.seekToLine(30));
        fuzzyCompare(seekbar.value, 1 / 3, 0.001);
    }

    function test_seekbarWithoutTimedLyrics() {
        LyricsService.controller = {synced: false, plainLines: Array(60).fill("纯文本")};
        tryCompare(view, "count", 60);
        view.positionViewAtEnd();
        verify(waitForPolish(popup.Window.window));
        const before = view.contentY;
        mouseClick(progress);
        compare(player.position, 90);
        verify(player.isPlaying);
        compare(view.contentY, before);
        LyricsService.controller = null;
        tryCompare(view, "count", 0);
        seekbar.forceActiveFocus();
        keyClick(Qt.Key_Right);
        compare(player.position, 95);
        keyClick(Qt.Key_Left);
        compare(player.position, 90);
        mousePress(progress, 20, 12);
        mouseMove(progress, progress.width + 10, 12, 10, Qt.LeftButton);
        compare(seekbar.value, 1);
        compare(findChild(seekbar, "seekTime").text, "2:58 / 3:00");
        player.position = 92;
        compare(seekbar.value, 1);
        mouseRelease(progress, progress.width + 10, 12);
        fuzzyCompare(player.position, player.length * 0.99, 0.01);
        mouseClick(progress, 1, 12);
        compare(player.position, 0.1);
        compare(player.playCalls, 0);
        tryCompare(seekbar, "committedSeekRatio", -1);
    }

    function test_seekbarUnavailable() {
        player.position = 60;
        player.canSeek = false;
        verify(!seekbar.canSeek);
        fuzzyCompare(seekbar.value, 1 / 3, 0.001);
        mouseClick(progress);
        compare(player.position, 60);
        player.canSeek = true;
        const height = popup.height;
        for (const length of [0, -5, NaN, Infinity]) {
            player.length = length;
            verify(!seekbar);
            mouseClick(progress);
            compare(player.position, 60);
            compare(popup.height, height);
        }
        player.length = 180;
        for (const key of ["lengthSupported", "positionSupported"]) {
            player[key] = false;
            verify(!seekbar);
            mouseClick(progress);
            compare(player.position, 60);
            player[key] = true;
            verify(seekbar.canSeek);
        }
        MprisController.activePlayer = null;
        verify(!seekbar);
        tryCompare(MprisController, "positionConsumers", 0);
    }

    function test_seekbarInterrupted() {
        player.position = 15;
        secondPlayer.position = 55;
        for (const change of [
            () => player.trackTitle = "另一首",
            () => player.trackChanged(),
            () => { player.canSeek = false; player.canSeek = true; },
            () => { popup.item.parentPopout = {shouldBeVisible: false}; popup.item.parentPopout = null; },
            () => MprisController.activePlayer = secondPlayer
        ]) {
            mousePress(progress, 80, 12);
            verify(seekbar.isSeeking);
            change();
            mouseRelease(progress, 160, 12);
            verify(!seekbar.isSeeking);
            compare(player.position, 15);
            compare(secondPlayer.position, 55);
            tryCompare(MprisController, "positionConsumers", 1);
        }
        mouseClick(progress);
        compare(secondPlayer.position, 90);
        MprisController.activePlayer = player;
        fuzzyCompare(seekbar.value, 15 / 180, 0.001);
        popup.active = false;
        try {
            tryCompare(MprisController, "positionConsumers", 0);
        } finally {
            popup.active = true;
        }
        tryCompare(MprisController, "positionConsumers", 1);
    }

    function test_nonSeekableLyrics() {
        player.isPlaying = false;
        player.canSeek = false;
        const controller = loadTimedLyrics([{t: 9.5, x: "同步歌词"}]);
        const row = view.itemAtIndex(0);
        mouseClick(row);
        compare(player.position, 0);
        player.canSeek = true;
        controller.settling = true;
        mouseClick(row);
        compare(player.position, 0);
        controller.settling = false;
        player.canPlay = false;
        mouseClick(row);
        compare(player.position, 9.5);
        compare(player.playCalls, 0);
        LyricsService.controller = {synced: false, plainLines: ["纯文本"]};
        verify(waitForPolish(popup.Window.window));
        mouseClick(view.itemAtIndex(0));
        compare(player.position, 9.5);
        compare(player.playCalls, 0);
    }

    function test_playerChangesDuringTap() {
        loadTimedLyrics([{t: 42, x: "测试行"}]);
        const row = view.itemAtIndex(0);
        mousePress(row);
        MprisController.activePlayer = secondPlayer;
        mouseRelease(row);
        compare(player.position, 0);
        compare(secondPlayer.position, 0);
        compare(secondPlayer.playCalls, 0);
    }

    function test_currentLyricChangesDuringTap() {
        player.isPlaying = false;
        const controller = loadTimedLyrics(Array.from({length: 60}, (_, i) => ({t: 2 * i, x: "测试行 " + i})));
        player.position = controller.lines[30].t;
        tryVerify(() => centered(30));
        const row = view.itemAtIndex(30);
        const before = view.contentY;
        mousePress(row);
        player.position = controller.lines[31].t + 0.5;
        wait(400);
        compare(view.contentY, before);
        mouseRelease(row);
        compare(player.position, 62.5);
        tryVerify(() => centered(31));
        mouseClick(view.itemAtIndex(31));
        compare(player.position, 62);
    }

    function test_invalidCue() {
        const controller = loadTimedLyrics([{t: 5, x: "测试行"}]);
        player.isPlaying = false;
        controller.lines = [{x: "无时间戳"}, {t: -1, x: "无效时间"}, {t: 10, x: "  "}];
        tryCompare(view, "count", 3);
        verify(waitForPolish(popup.Window.window));
        for (let i = 0; i < view.count; ++i)
            mouseClick(view.itemAtIndex(i));
        compare(player.position, 0);
        compare(player.playCalls, 0);
    }
}
