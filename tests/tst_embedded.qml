import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

WidgetTest {
    name: "Embedded"

    function test_embeddedLrc() {
        player.isPlaying = false;
        player.position = 29.45;
        const controller = loadEmbeddedLyrics("[00:00.00]开头\r\n[00:29.46]テスト\r\n[01:03.50]第三行");
        compare(view.count, 3);
        compare(widget.bar.displayText, "开头");
        checkPopupLine(view.itemAtIndex(1), "テスト");
        player.position = 29.46;
        compare(widget.session.activeLine, 1);
        compare(horizontalLabel.text, "テスト");
        compare(verticalLabel.text, "テスト");
        const last = view.itemAtIndex(2);
        mouseMove(last, 10, 8);
        tryCompare(last, "color", Theme.onSurface_12);
        mouseClick(last);
        compare(player.position, 63.5);
        compare(player.playCalls, 1);
        verify(last.highlighted);
        mouseClick(view.itemAtIndex(1));
        compare(player.position, 29.46);
        compare(widget.session.activeLine, 1);
        mouseClick(view.itemAtIndex(0));
        compare(player.position, 0.1);
        // Keep the shared controller and its original text intact for DMS.
        verify(!controller.synced && !controller.canSeekLines);
        compare(controller.lines.length, 0);
        compare(controller.plainLines[2], "[01:03.50]第三行");
        compare(ProcessLog.starts, 0);
    }

    function test_embeddedLrcClock() {
        player.isPlaying = false;
        const controller = loadEmbeddedLyrics("[00:00.12]第一行\n[00:00.48]第二行\n[00:12]第三行");
        compare(widget.session.activeLine, -1);
        wait(160);
        compare(widget.session.activeLine, -1);
        player.isPlaying = true;
        tryCompare(widget.session, "activeLine", 0, 1000);
        compare(widget.bar.displayText, "第一行");
        tryCompare(widget.session, "activeLine", 1, 1000);
        player.position = 16;
        compare(widget.session.activeLine, 2);
        player.position = 3;
        compare(widget.session.activeLine, 1);
        controller.receive(controller.serial, {result: {
            found: true, synced: [{t: 0, x: "提供方"}], plain: "[00:02]另一行"
        }}, false, null);
        tryCompare(view, "count", 1);
        compare(widget.bar.displayText, "提供方");
        mouseClick(view.itemAtIndex(0));
        compare(player.position, 0.1);
    }

    function test_embeddedLrcFollow() {
        player.isPlaying = false;
        player.position = 24;
        const lines = Array.from({length: 60}, (_, i) =>
            `[0${Math.floor(i / 30)}:${String(i * 2 % 60).padStart(2, "0")}.00]示例 ${i}`);
        loadEmbeddedLyrics(lines.join("\n"));
        tryVerify(() => centered(12));
        mouseWheel(view, 30, 90, 0, -360);
        tryVerify(() => view.browsing && !view.moving);
        mouseClick(progress);
        tryVerify(() => !view.browsing && centered(45));
        compare(widget.bar.displayText, "示例 45");
        verify(!player.isPlaying);
        player.position = 119;
        tryVerify(() => centered(59));
        player.position = 0;
        tryVerify(firstAtTop);
    }

    function test_embeddedLrcFormat() {
        player.isPlaying = false;
        loadEmbeddedLyrics("\uFEFF[ti:示例]\n[ar:测试]\n\n[00:30][0:02.5]重复\n[00:12.345]原文\n[00:12.345]译文\n[offset:+100]");
        compare(view.count, 3);
        compare(widget.session.activeLine, -1);
        checkPopupLine(view.itemAtIndex(0), "重复");
        checkPopupLine(view.itemAtIndex(1), "原文 / 译文");
        checkPopupLine(view.itemAtIndex(2), "重复");
        for (const [index, seconds] of [2.4, 12.245, 29.9].entries()) {
            mouseClick(view.itemAtIndex(index));
            compare(player.position, seconds);
            compare(widget.session.activeLine, index);
        }
    }

    function test_embeddedPlainText() {
        for (const text of ["纯文本", "[00:65.00]无效秒数", "[00:10]只有一行带时间\n普通行", "[ar:正文]", "[00:00.00]"]) {
            loadEmbeddedLyrics(text);
            compare(widget.session.activeLine, -1);
            compare(widget.bar.displayText, text.split("\n")[0]);
            const first = view.itemAtIndex(0);
            verify(!first.seekable);
            mouseClick(first);
            compare(player.position, 0);
        }
    }

    function test_embeddedLrcSeekGuards() {
        player.isPlaying = false;
        player.canSeek = false;
        player.position = 5;
        const controller = loadEmbeddedLyrics("[00:02]第一行\n[00:17]第二行");
        compare(widget.bar.displayText, "第一行");
        const row = view.itemAtIndex(1);
        verify(!row.seekable);
        mouseClick(row);
        player.canSeek = true;
        for (const flag of ["settling", "refreshPending"]) {
            controller[flag] = true;
            verify(!row.seekable);
            mouseClick(row);
            controller[flag] = false;
        }
        player.length = 0;
        verify(!row.seekable);
        player.length = 180;
        for (const flag of ["positionSupported", "lengthSupported"]) {
            player[flag] = false;
            verify(!row.seekable);
            player[flag] = true;
        }
        verify(row.seekable);
        mousePress(row);
        MprisController.activePlayer = secondPlayer;
        mouseRelease(row);
        compare(player.position, 5);
        compare(player.playCalls, 0);
        compare(secondPlayer.position, 0);
        compare(secondPlayer.playCalls, 0);
    }

    function test_embeddedLrcReplaced() {
        const controller = loadEmbeddedLyrics("[00:00]旧行\n[00:10]下一行");
        const row = view.itemAtIndex(1);
        const point = row.mapToItem(view, 10, 8);
        mousePress(view, point.x, point.y);
        controller.plainLines = ["[00:00]新行", "[00:20]下一行"];
        verify(waitForPolish(popup.Window.window));
        mouseRelease(view, point.x, point.y);
        compare(player.position, 0);
        compare(widget.bar.displayText, "新行");
        controller.plainLines = ["正文"];
        compare(widget.session.activeLine, -1);
        compare(widget.bar.displayText, "正文");
        player.position = 30;
        compare(widget.session.activeLine, -1);
        controller.plainLines = ["[00:00]开始", "[00:20]结束"];
        compare(widget.bar.displayText, "结束");
        LyricsService.controller = null;
        compare(widget.session.activeLine, -1);
        compare(widget.bar.displayText, player.trackTitle);
    }

    function test_embeddedLrcTranslation() {
        player.position = 22;
        const controller = loadEmbeddedLyrics("[00:00]First\n[00:20]Second");
        PluginService.saved = {translateLyrics: true};
        expectRequest("Second").finish('[[["第二行"]]]');
        compare(widget.bar.displayText, "第二行");
        const previous = expectRequest("First");
        controller.plainLines = ["[00:01.00]New"];
        verify(!previous.running);
        previous.finish('[[["旧翻译"]]]');
        expectRequest("New").finish('[[["新翻译"]]]');
        tryCompare(view, "count", 1);
        compare(widget.bar.displayText, "新翻译");
        verify(waitForPolish(popup.Window.window));
        checkPopupLine(view.itemAtIndex(0), "新翻译", "New");
        mouseClick(view.itemAtIndex(0).children[1]);
        compare(player.position, 1);
    }
}
