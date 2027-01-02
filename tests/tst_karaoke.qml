import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

WidgetTest {
    name: "Karaoke"

    function fillOf(label) {
        return findChild(label, "karaokeFill");
    }

    function checkFill(label, fraction) {
        const fill = fillOf(label);
        verify(!!fill && fill.clip && label.sweeping);
        compare(label.lineCount, 1);
        const spare = label.width - label.contentWidth;
        const start = label.horizontalAlignment === Text.AlignRight ? spare
            : label.horizontalAlignment === Text.AlignHCenter ? spare / 2 : 0;
        fuzzyCompare(fill.width, start + label.contentWidth * fraction, 0.5);
        compare(fill.children[0].text, label.text);
        compare(fill.children[0].color, label.sungColor);
    }

    function test_karaokeWords() {
        player.isPlaying = false;
        player.canSeek = false;
        const words = [{x: "甲", t: 2, e: 3}, {x: "乙丙", t: 5}, {x: "丁", t: 7, e: 9}];
        const controller = loadTimedLyrics([{t: 1, e: 11, x: "甲乙丙丁", w: words}, {t: 14, x: "末句"}]);
        verify(!horizontalLabel.sweeping && !verticalLabel.sweeping);
        const label = view.itemAtIndex(0).children[0];
        verify(!label.sweeping);
        // Unequal word durations, a late start, rests and a missing word end.
        for (const [at, fraction] of [[1.5, 0], [2.5, 0.125], [4, 0.25], [6, 0.5], [8, 0.875], [10, 1], [3, 0.25]]) {
            player.position = at;
            for (const text of [label, horizontalLabel, verticalLabel])
                checkFill(text, fraction);
            verify(!view.itemAtIndex(1).children[0].sweeping);
        }
        compare(controller.lines[0].parts[0].w[1].e, 5); // Do not alter DMS timing data.
        player.position = 14;
        verify(!label.sweeping);
        checkFill(horizontalLabel, 0);
        compare(player.playCalls, 0);
    }

    function test_karaokeEmbeddedWords() {
        player.isPlaying = false;
        const source = "[00:02][00:12]<00:02.50>甲<00:03>乙<00:06.000>";
        const controller = loadEmbeddedLyrics(source + "\n[offset:+100]");
        compare(controller.plainLines[0], source);
        for (const start of [1.9, 11.9]) {
            player.position = start + 0.75;
            compare(horizontalLabel.text, "甲乙");
            checkFill(horizontalLabel, 0.25);
            const row = view.itemAtIndex(widget.session.activeLine);
            checkPopupLine(row, "甲乙");
            player.position = start + 2.5;
            checkFill(row.children[0], 0.75);
            player.position = start + 4.5;
            checkFill(horizontalLabel, 1);
        }
        mouseClick(view.itemAtIndex(0));
        compare(player.position, 1.9);
        checkFill(horizontalLabel, 0);
    }

    function test_karaokeLineTiming() {
        player.isPlaying = false;
        player.length = 30;
        loadEmbeddedLyrics("[00:02]重复\n[00:10]重复\n[00:14]\n[00:20]最后");
        for (const [at, fraction] of [[4, 0.25], [8, 0.75], [10, 0], [12, 0.5], [3, 0.125], [25, 0.5]]) {
            player.position = at;
            checkFill(horizontalLabel, fraction);
            checkFill(view.itemAtIndex(widget.session.activeLine).children[0], fraction);
        }
        player.lengthSupported = false;
        verify(!horizontalLabel.sweeping); // No known end for the final cue.
        player.position = 15;
        compare(horizontalLabel.text, player.trackTitle);
        verify(!horizontalLabel.sweeping);
        player.position = 6;
        checkFill(horizontalLabel, 0.5);
        LyricsService.controller = {player, synced: true, lines: [{t: 2, e: 7, x: "替换"}, {t: 18, x: "后续"}]};
        checkFill(horizontalLabel, 0.8);
        player.position = 9;
        checkFill(horizontalLabel, 1);
        for (const state of [{pending: true}, {synced: false, plainLines: ["纯文本"]}, null]) {
            LyricsService.controller = state;
            verify(!horizontalLabel.sweeping && !verticalLabel.sweeping);
            compare(horizontalLabel.color, Theme.widgetTextColor);
        }
    }

    function test_karaokeBarClock() {
        player.isPlaying = false;
        player.position = 2;
        player.rate = 2;
        loadTimedLyrics([{t: 1, x: "横栏"}, {t: 5, x: "下句"}]);
        popup.active = false;
        try {
            checkFill(horizontalLabel, 0.25);
            const fill = fillOf(horizontalLabel);
            player.isPlaying = true;
            tryVerify(() => fill.width > horizontalLabel.contentWidth * 0.4, 550);
            player.isPlaying = false;
            const paused = fill.width;
            wait(120);
            compare(fill.width, paused);
            player.position = 1.5;
            checkFill(horizontalLabel, 0.125);
            compare(player.playCalls, 0);
        } finally {
            popup.active = true;
        }
        verify(waitForPolish(popup.Window.window));
        checkFill(view.itemAtIndex(0).children[0], 0.125);
    }

    function test_karaokeTranslation() {
        player.isPlaying = false;
        player.position = 4;
        PluginService.saved = {translateLyrics: true, barLyricStyle: {color: "#ffac12"},
                               currentLyricStyle: {color: "#00bbad"}, upcomingLyricStyle: {color: "#d0cdca"}};
        loadEmbeddedLyrics("[00:02]Test\n[00:10]后续");
        checkFill(horizontalLabel, 0.25);
        expectRequest("Test").finish('[[["测试文字"]]]');
        const row = view.itemAtIndex(0);
        checkPopupLine(row, "测试文字", "Test");
        for (const alignment of ["left", "center", "right"]) {
            PluginService.savePluginData(widget.pluginId, "lyricAlignment", alignment);
            verify(waitForPolish(popup.Window.window));
            for (const label of [row.children[0], row.children[1]]) {
                checkFill(label, 0.25);
                compare(label.sungColor, Qt.color("#00bbad"));
                verify(label.color.a < label.sungColor.a);
            }
            for (const label of [horizontalLabel, verticalLabel]) {
                compare(label.text, "测试文字");
                checkFill(label, 0.25);
                compare(label.sungColor, Qt.color("#ffac12"));
            }
        }
        compare(ProcessLog.starts, 1);
    }

    function test_karaokeWrappedAndScrolling() {
        player.isPlaying = false;
        PluginService.saved = {maxTextWidth: 80, lyricAlignment: "center", currentLyricStyle: {size: 32}};
        const text = "甲乙丙丁".repeat(5);
        loadTimedLyrics([{t: 0, x: text}, {t: 10, x: "下一句"}]);
        const label = view.itemAtIndex(0).children[0];
        const frame = horizontalViewport.children[0];
        verify(label.lineCount > 1 && verticalLabel.lineCount === 2 && frame.overflow > 0);
        const size = label.height;
        const fill = fillOf(label);
        player.position = 9;
        verify(fill.y > 0 && fillOf(verticalLabel).y > 0);
        compare(frame.offset, frame.overflow);
        player.position = 5;
        checkFill(horizontalLabel, 0.5);
        fuzzyCompare(frame.offset, frame.overflow / 2, 0.5);
        player.position = 1;
        compare(frame.offset, 0);
        compare(fill.y, 0);
        compare(fillOf(verticalLabel).y, 0);
        compare(label.height, size);
        PluginService.savePluginData(widget.pluginId, "scrollLongLyrics", false);
        verify(horizontalLabel.truncated);
        checkFill(horizontalLabel, 0.1);
    }

    function test_karaokePixels() {
        // Check the rendered glyphs too: clip geometry alone cannot catch
        // text drawn on a different baseline or behind the pending color.
        player.isPlaying = false;
        player.position = 2.5;
        PluginService.saved = {lyricAlignment: "center", currentLyricStyle: {color: "#00ff00", size: 32},
                               upcomingLyricStyle: {color: "#ff0000"}};
        loadTimedLyrics([{t: 0, e: 10, x: "田".repeat(16)}]);
        const label = view.itemAtIndex(0).children[0];
        compare(label.lineCount, 2);
        function colors() {
            // QtTest grabs the window in device pixels, even for a nested item.
            const image = grabImage(popup.Window.window.contentItem);
            const at = label.mapToItem(null, 0, 0);
            const scale = popup.Window.window.devicePixelRatio;
            const sung = [0, 0], pending = [0, 0];
            for (let y = Math.round(at.y * scale); y < (at.y + label.height) * scale; y += 2) {
                const row = y < (at.y + label.height / 2) * scale ? 0 : 1;
                for (let x = Math.round(at.x * scale); x < (at.x + label.width) * scale; x += 2) {
                    const delta = image.green(x, y) - image.red(x, y);
                    if (delta > 80)
                        ++sung[row];
                    if (delta < -80)
                        ++pending[row];
                }
            }
            return {sung, pending};
        }
        const first = colors();
        verify(first.sung[0] > 0 && first.pending[0] > 0);
        verify(first.sung[1] === 0 && first.pending[1] > 0);
        player.position = 9;
        const second = colors();
        verify(second.sung[0] > first.sung[0] && second.pending[0] === 0);
        verify(second.sung[1] > 0 && second.pending[1] > 0);
        player.position = 11;
        compare(colors().pending, [0, 0]);
    }

    function test_karaokeSettings() {
        player.isPlaying = false;
        player.position = 4;
        loadTimedLyrics([{t: 0, x: "测试"}, {t: 8, x: "后续"}]);
        const label = view.itemAtIndex(0).children[0];
        const main = control(settings, "karaoke");
        widget.parentScreen = {height: 900, y: 0};
        PluginService.writes = 0;
        rightClickWidget();
        verify(waitForPolish(popup.Window.window));
        const toggle = control(dialogContents(PopoutManager.current).page, "karaoke");
        verify(main.value && toggle.value && widget.session.karaoke);
        compare(PluginService.writes, 0);
        mouseClick(toggle, 12, 12);
        tryCompare(widget.session, "karaoke", false);
        verify(!main.value && !label.sweeping && !horizontalLabel.sweeping);
        compare(label.color, Theme.primary);
        compare(horizontalLabel.color, Theme.widgetTextColor);
        rightClickWidget();
        mouseClick(main, 12, 12);
        tryCompare(widget.session, "karaoke", true);
        checkFill(label, 0.5);
        Theme.reduceMotion = true;
        verify(!label.sweeping && !verticalLabel.sweeping);
        compare(label.color, Theme.primary);
        Theme.reduceMotion = false;
        checkFill(horizontalLabel, 0.5);
        compare(PluginService.writes, 2);
    }
}
