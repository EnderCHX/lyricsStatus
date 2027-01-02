import QtQuick
import Quickshell.Io
import qs.Services

WidgetTest {
    name: "Translation"

    function test_translationToggle() {
        const toggle = control(settings, "translateLyrics");
        verify(!!toggle);
        tryCompare(toggle, "isInitialized", true);
        compare(toggle.value, false);
        LyricsService.controller = {
            synced: true,
            player,
            lines: [{t: 0, x: "Hello world"}, {t: 10, x: "你好"}, {t: 20, x: "こんにちは"}, {t: 30, x: "… 123 🎵"}]
        };
        verify(waitForPolish(popup.Window.window));
        compare(ProcessLog.starts, 0);
        mouseClick(toggle, 12, 12);
        tryCompare(widget.session, "translateLyrics", true);
        const first = expectRequest("Hello world");
        compare(widget.bar.displayText, "Hello world");
        checkPopupLine(view.itemAtIndex(0), "Hello world");
        first.finish('[[["你好，","Hello"],["世界","world"]],null,"en"]');
        compare(widget.bar.displayText, "你好，世界");
        compare(horizontalLabel.text, "你好，世界");
        compare(verticalLabel.text, "你好，世界");
        verify(view.itemAtIndex(0).highlighted);
        checkPopupLine(view.itemAtIndex(0), "你好，世界", "Hello world");
        checkPopupLine(view.itemAtIndex(1), "你好");
        expectRequest("こんにちは").finish('[[["您好"]]]');
        checkPopupLine(view.itemAtIndex(2), "您好", "こんにちは");
        compare(ProcessLog.starts, 2);
        mouseClick(toggle, 12, 12);
        tryCompare(widget.session, "translateLyrics", false);
        compare(widget.bar.displayText, "Hello world");
        checkPopupLine(view.itemAtIndex(0), "Hello world");
    }

    function test_openAfterTranslation() {
        player.isPlaying = false;
        const controller = loadTimedLyrics([{t: 0, x: "First"}, {t: 12, x: "Second"}]);
        popup.active = false;
        try {
            PluginService.saved = {translateLyrics: true};
            expectRequest("First").finish('[[["第一句"]]]');
            expectRequest("Second").finish('[[["第二句"]]]');
            player.position = controller.lines[1].t;
            compare(horizontalLabel.text, "第二句");
            compare(verticalLabel.text, "第二句");
        } finally {
            popup.active = true;
        }
        verify(waitForPolish(popup.Window.window));
        verify(view.itemAtIndex(1).highlighted);
        checkPopupLine(view.itemAtIndex(0), "第一句", "First");
        checkPopupLine(view.itemAtIndex(1), "第二句", "Second");
        compare(ProcessLog.starts, 2);
    }

    function test_translationDuringSeek() {
        const controller = loadTimedLyrics([
            {t: 1, x: "First"}, {t: 12, x: "Repeated"}, {t: 23, x: "Last"}, {t: 34, x: "Repeated"}
        ]);
        player.position = controller.lines[1].t;
        PluginService.saved = {translateLyrics: true};
        const first = expectRequest("Repeated");
        mouseClick(view.itemAtIndex(2));
        compare(controller.activeIndex, 2);
        first.finish('[[["重复"]]]');
        checkPopupLine(view.itemAtIndex(1), "重复", "Repeated");
        checkPopupLine(view.itemAtIndex(3), "重复", "Repeated");
        expectRequest("Last").finish('[[["末行"]]]');
        compare(widget.bar.displayText, "末行");
        checkPopupLine(view.itemAtIndex(2), "末行", "Last");
        expectRequest("First").finish('[[["首行"]]]');
        compare(ProcessLog.starts, 3);
        verify(waitForPolish(popup.Window.window));
        mouseClick(view.itemAtIndex(3).children[1]);
        compare(player.position, 34);
        compare(widget.bar.displayText, "重复");
        checkPopupLine(view.itemAtIndex(3), "重复", "Repeated");
        mouseClick(view.itemAtIndex(1).children[0]);
        compare(player.position, 12);
        player.position = 14;
        mouseClick(view.itemAtIndex(1).children[1]);
        compare(player.position, 12);
    }

    function test_translationPlainAndFailures() {
        LyricsService.controller = {synced: false, plainLines: ["", "  A & B + 1  ", "Bad", "Offline", "Next", "Unchanged"]};
        PluginService.saved = {translateLyrics: true};
        expectRequest("A & B + 1").finish('[[["甲和乙加一"]]]');
        compare(widget.bar.displayText, "甲和乙加一");
        expectRequest("Bad").finish('[[[{"invalid":true}]]]');
        expectRequest("Offline").finish('[[["忽略"]]]', 28);
        expectRequest("Next").finish('[[["下一行"]]]');
        expectRequest("Unchanged").finish('[[["Unchanged"]]]');
        verify(waitForPolish(popup.Window.window));
        checkPopupLine(view.itemAtIndex(1), "甲和乙加一", "A & B + 1");
        checkPopupLine(view.itemAtIndex(2), "Bad");
        checkPopupLine(view.itemAtIndex(3), "Offline");
        checkPopupLine(view.itemAtIndex(4), "下一行", "Next");
        checkPopupLine(view.itemAtIndex(5), "Unchanged");
        mouseClick(view.itemAtIndex(4).children[1]);
        compare(player.position, 0);
        compare(ProcessLog.starts, 5);
    }

    function test_bilingualLayoutAndScroll() {
        popup.width = 290;
        const original = "This is a long test sentence that needs several lines in a narrow window.";
        const translated = "这是一段很长的测试文本，在较窄的窗口里应该自动换行。";
        loadTimedLyrics(Array.from({length: 30}, (_, i) => ({t: 2 * i, x: original})));
        PluginService.saved = {translateLyrics: true, maxCharacters: 12};
        expectRequest(original).finish(JSON.stringify([[[translated]]]));
        compare(widget.bar.displayText, translated.slice(0, 11) + "…");
        verify(waitForPolish(popup.Window.window));
        for (const row of [view.itemAtIndex(0), view.itemAtIndex(1)]) {
            checkPopupLine(row, translated, original);
            const main = row.children[0];
            const source = row.children[1];
            verify(main.lineCount > 1 && source.lineCount > 1);
            verify(source.y >= main.y + main.height);
            verify(source.y + source.height <= row.height + 1);
        }
        insideCover(column);
        insideCover(view);
        const before = view.contentY;
        mouseDrag(view.itemAtIndex(0).children[1], 20, 8, 0, -90, Qt.LeftButton, Qt.NoModifier, 10);
        verify(view.contentY > before);
        compare(player.position, 0);
        view.cancelFlick();
        view.positionViewAtEnd();
        verify(waitForPolish(popup.Window.window));
        const last = view.itemAtIndex(29);
        checkPopupLine(last, translated, original);
        verify(last.mapToItem(view, 0, last.height).y <= view.height + 1);
        mouseClick(last.children[1]);
        compare(player.position, 58);
        compare(ProcessLog.starts, 1);
    }

    function test_translationUnavailable() {
        LyricsService.controller = {synced: false, plainLines: ["First", "Second", "Third", "Fourth"]};
        PluginService.saved = {translateLyrics: true};
        expectRequest("First").finish("not JSON");
        expectRequest("Second").finish("", 22);
        expectRequest("Third").finish("", 22);
        compare(widget.bar.displayText, "First");
        compare(ProcessLog.current, null);
        compare(ProcessLog.starts, 3);
        LyricsService.controller = {synced: false, plainLines: ["Restored"]};
        expectRequest("Restored").finish('[[["已恢复"]]]');
        compare(widget.bar.displayText, "已恢复");
    }

    function test_translationMissingCurl() {
        ProcessLog.failToStart = true;
        LyricsService.controller = {synced: false, plainLines: ["Original", "Skipped"]};
        PluginService.saved = {translateLyrics: true};
        tryCompare(ProcessLog, "starts", 1);
        compare(widget.bar.displayText, "Original");
        compare(widget.session.translations.activeTranslation, null);
    }

    function test_translationSourceReplaced() {
        const controller = loadTimedLyrics([{t: 0, x: "Before"}, {t: 6, x: "Skipped"}]);
        PluginService.saved = {translateLyrics: true};
        const previous = expectRequest("Before");
        controller.lines = controller.prepareLines([{t: 0, x: "After"}], {});
        verify(!previous.running);
        previous.finish('[[["过期"]]]');
        expectRequest("After").finish('[[["更新"]]]');
        compare(widget.bar.displayText, "更新");
        checkPopupLine(view.itemAtIndex(0), "更新", "After");
        controller.plainLines = ["Plain"];
        controller.synced = false;
        expectRequest("Plain").finish('[[["纯文本"]]]');
        compare(widget.bar.displayText, "纯文本");
        checkPopupLine(view.itemAtIndex(0), "纯文本", "Plain");
        compare(ProcessLog.starts, 3);
    }

    function test_translationSwitchPlayer() {
        LyricsService.controller = {player: player, synced: false, plainLines: ["Shared", "Old"]};
        PluginService.saved = {translateLyrics: true};
        const pending = expectRequest("Shared");
        MprisController.activePlayer = secondPlayer;
        verify(!pending.running);
        pending.finish('[[["旧译文"]]]');
        wait(0); // Process queued Qt.callLater callbacks before the new lyrics arrive.
        compare(ProcessLog.starts, 1);
        LyricsService.controller = {player: secondPlayer, synced: false, plainLines: ["Shared"]};
        const next = expectRequest("Shared");
        compare(widget.bar.displayText, "Shared");
        next.finish('[[["新译文"]]]');
        compare(widget.bar.displayText, "新译文");
        compare(ProcessLog.starts, 2);
    }

    function test_translationPrivacy() {
        LyricsService.controller = {synced: false, plainLines: ["Local", "Ignored"]};
        PluginService.saved = {translateLyrics: "false"};
        wait(0);
        compare(ProcessLog.starts, 0);
        LyricsService.allowed = false;
        PluginService.saved = {translateLyrics: true, onlyWhenPlaying: true};
        wait(0);
        compare(ProcessLog.starts, 0);
        player.isPlaying = false;
        LyricsService.allowed = true;
        wait(0);
        compare(ProcessLog.starts, 0);
        player.isPlaying = true;
        const pending = expectRequest("Local");
        PluginService.saved = {translateLyrics: false};
        verify(!pending.running);
        pending.finish('[[["过期"]]]');
        compare(widget.bar.displayText, "Local");
        compare(ProcessLog.starts, 1);
    }
}
