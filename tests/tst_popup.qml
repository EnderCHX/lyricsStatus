import QtQuick
import QtTest
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Common
import qs.DCommon.Common
import qs.Services

Item {
    width: 900
    height: 950

    LyricsStatusSettings { id: settings; x: 450; width: 420 }
    LyricsStatus { id: widget; pluginData: settings.saved }
    Loader { id: horizontal; sourceComponent: widget.horizontalBarPill }
    Loader { id: vertical; sourceComponent: widget.verticalBarPill }
    Loader { id: popup; width: widget.popoutWidth - 32; sourceComponent: widget.popoutContent }
    MprisPlayer { id: secondPlayer; isPlaying: false; canGoNext: false; trackTitle: "第二个播放器" }

    Component {
        id: controllerFactory
        LyricsController {
            player: MprisController.activePlayer
            playing: player?.isPlaying ?? false
            track: ({length: 180})
        }
    }

    TestCase {
        name: "LyricsStatus"
        when: windowShown

        readonly property var player: MprisController.player
        readonly property var cover: popup.item?.children[0]
        readonly property var column: popup.item?.children[1]
        readonly property var header: column?.children[0]
        readonly property var buttons: header?.children[1].item.children
        readonly property var body: column?.children[column.children.length - 1]
        readonly property var view: body?.children[body.children.length - 1]

        function initTestCase() {
            // DCommon's spring animations normally use Quickshell's native solver.
            Style.settings = {reduceMotion: true};
        }

        function init() {
            failOnWarning(/.*/);
            settings.saved = {};
            LyricsService.allowed = true;
            ProcessLog.starts = 0;
            ProcessLog.failToStart = false;
            player.canPlay = player.canSeek = true;
            player.position = player.playCalls = 0;
            player.skipped = 0;
            secondPlayer.skipped = 0;
            secondPlayer.position = secondPlayer.playCalls = 0;
            secondPlayer.isPlaying = false;
            player.isPlaying = player.canGoPrevious = player.canTogglePlaying = player.canGoNext = true;
            MprisController.activePlayer = player;
            Theme.windowRadius = 24;
            popup.width = widget.popoutWidth - 32;
            TrackArtService.ready = true;
            TrackArtService.resolvedArtUrl = "";
            LyricsService.controller = {synced: true, activeIndex: 0, lines: [{x: "测试"}]};
            tryCompare(view, "count", 1);
            verify(waitForPolish(popup.Window.window));
        }

        function loadTimedLyrics(lines) {
            const controller = createTemporaryObject(controllerFactory, widget);
            controller.lines = controller.prepareLines(lines, {});
            controller.synced = true;
            controller.state = "ready";
            controller.requestedKey = controller.trackKey;
            controller.requestedDuration = controller.duration;
            controller.enabled = true;
            LyricsService.controller = controller;
            tryCompare(view, "count", lines.length);
            verify(waitForPolish(popup.Window.window));
            return controller;
        }

        function test_playFromLine() {
            const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 15.25, x: "重复句"}, {t: 71.5, x: "重复句"}]);
            const last = view.itemAtIndex(2);
            mouseMove(last, 10, 8);
            tryCompare(last.children[0].font, "underline", true);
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
            mouseClick(body.children[0]);
            compare(player.position, 15.25);
            mouseClick(view.itemAtIndex(0));
            compare(player.position, 0.1); // DMS clamps a zero timestamp to the start.
            compare(player.playCalls, 1);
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
            mouseClick(body.children[0]);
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
            const controller = loadTimedLyrics([{t: 1, x: "第一句"}, {t: 12, x: "第二句"}]);
            controller.activeIndex = 0;
            mousePress(body.children[0]);
            controller.activeIndex = 1;
            mouseRelease(body.children[0]);
            compare(player.position, 0);
            mouseClick(body.children[0]);
            compare(player.position, 12);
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

        function test_scrollTimedLyrics() {
            loadTimedLyrics(Array.from({length: 60}, (_, i) => ({t: 1 + i * 2, x: "测试行 " + i})));
            const start = view.itemAtIndex(8);
            mouseDrag(start, 40, 8, 0, -120, Qt.LeftButton, Qt.NoModifier, 10);
            verify(view.contentY > view.originY);
            compare(player.position, 0);
            view.cancelFlick();
            view.positionViewAtEnd();
            verify(waitForPolish(popup.Window.window));
            mouseClick(view.itemAtIndex(59));
            compare(player.position, 119);
        }

        function insideCover(item) {
            const pos = item.mapToItem(cover, 0, 0);
            const dx = Math.min(pos.x, cover.width - pos.x - item.width);
            const dy = Math.min(pos.y, cover.height - pos.y - item.height);
            const r = Math.min(cover.radius, cover.width / 2, cover.height / 2);
            verify(dx >= 0 && dy >= 0, "outside cover");
            verify(Math.hypot(Math.max(0, r - dx), Math.max(0, r - dy)) <= r + 0.01,
                   "crosses rounded corner at radius " + r);
        }

        function expectRequest(text) {
            tryVerify(() => !!ProcessLog.current);
            const request = ProcessLog.current;
            compare(request.input, text);
            verify(!request.stdinEnabled);
            verify(request.command.includes("q@-"));
            verify(!request.command.join(" ").includes(text));
            return request;
        }

        function checkPopupLine(row, main, original = "") {
            verify(!!row && row.children.length >= 2, "Missing lyric labels");
            const primary = row.children[0];
            const secondary = row.children[1];
            compare(primary.text, main);
            compare(secondary.text, original);
            compare(secondary.visible, !!original);
            compare(row.Accessible.name, original ? main + "\n" + original : main);
            if (original)
                verify(secondary.font.pixelSize < primary.font.pixelSize);
        }

        function test_translationToggle() {
            const toggle = Array.from(settings.children).find(child => child.settingKey === "translateLyrics");
            verify(!!toggle);
            tryCompare(toggle, "isInitialized", true);
            compare(toggle.value, false);
            LyricsService.controller = {
                synced: true,
                activeIndex: 0,
                lines: [{x: "Hello world"}, {x: "你好"}, {x: "こんにちは"}, {x: "… 123 🎵"}]
            };
            verify(waitForPolish(popup.Window.window));
            compare(ProcessLog.starts, 0);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "translateLyrics", true);
            const first = expectRequest("Hello world");
            compare(widget.displayText, "Hello world");
            checkPopupLine(body.children[0], "Hello world");
            first.finish('[[["你好，","Hello"],["世界","world"]],null,"en"]');
            compare(widget.displayText, "你好，世界");
            compare(horizontal.item.children[0].children[1].text, "你好，世界");
            compare(vertical.item.children[0].children[1].text, "你好，世界");
            checkPopupLine(body.children[0], "你好，世界", "Hello world");
            checkPopupLine(view.itemAtIndex(0), "你好，世界", "Hello world");
            checkPopupLine(view.itemAtIndex(1), "你好");
            expectRequest("こんにちは").finish('[[["您好"]]]');
            checkPopupLine(view.itemAtIndex(2), "您好", "こんにちは");
            compare(ProcessLog.starts, 2);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "translateLyrics", false);
            compare(widget.displayText, "Hello world");
            checkPopupLine(body.children[0], "Hello world");
            checkPopupLine(view.itemAtIndex(0), "Hello world");
        }

        function test_openAfterTranslation() {
            player.isPlaying = false;
            const controller = loadTimedLyrics([{t: 0, x: "First"}, {t: 12, x: "Second"}]);
            popup.active = false;
            try {
                settings.saved = {translateLyrics: true};
                expectRequest("First").finish('[[["第一句"]]]');
                expectRequest("Second").finish('[[["第二句"]]]');
                controller.activeIndex = 1;
                compare(horizontal.item.children[0].children[1].text, "第二句");
                compare(vertical.item.children[0].children[1].text, "第二句");
            } finally {
                popup.active = true;
            }
            verify(waitForPolish(popup.Window.window));
            checkPopupLine(body.children[0], "第二句", "Second");
            checkPopupLine(view.itemAtIndex(0), "第一句", "First");
            checkPopupLine(view.itemAtIndex(1), "第二句", "Second");
            compare(ProcessLog.starts, 2);
        }

        function test_translationDuringSeek() {
            const controller = loadTimedLyrics([
                {t: 1, x: "First"}, {t: 12, x: "Repeated"}, {t: 23, x: "Last"}, {t: 34, x: "Repeated"}
            ]);
            controller.activeIndex = 1;
            settings.saved = {translateLyrics: true};
            const first = expectRequest("Repeated");
            mouseClick(view.itemAtIndex(2));
            compare(controller.activeIndex, 2);
            first.finish('[[["重复"]]]');
            checkPopupLine(view.itemAtIndex(1), "重复", "Repeated");
            checkPopupLine(view.itemAtIndex(3), "重复", "Repeated");
            expectRequest("Last").finish('[[["末行"]]]');
            compare(widget.displayText, "末行");
            checkPopupLine(body.children[0], "末行", "Last");
            expectRequest("First").finish('[[["首行"]]]');
            compare(ProcessLog.starts, 3);
            verify(waitForPolish(popup.Window.window));
            mouseClick(view.itemAtIndex(3).children[1]);
            compare(player.position, 34);
            compare(widget.displayText, "重复");
            checkPopupLine(body.children[0], "重复", "Repeated");
            mouseClick(view.itemAtIndex(1).children[0]);
            compare(player.position, 12);
            player.position = 14;
            mouseClick(body.children[0].children[1]);
            compare(player.position, 12);
        }

        function test_translationPlainAndFailures() {
            LyricsService.controller = {synced: false, plainLines: ["", "  A & B + 1  ", "Bad", "Offline", "Next", "Unchanged"]};
            settings.saved = {translateLyrics: true};
            expectRequest("A & B + 1").finish('[[["甲和乙加一"]]]');
            compare(widget.displayText, "甲和乙加一");
            checkPopupLine(body.children[0], "甲和乙加一", "A & B + 1");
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
            settings.saved = {translateLyrics: true, maxCharacters: 12};
            expectRequest(original).finish(JSON.stringify([[[translated]]]));
            compare(widget.displayText, translated.slice(0, 11) + "…");
            verify(waitForPolish(popup.Window.window));
            for (const row of [body.children[0], view.itemAtIndex(0)]) {
                checkPopupLine(row, translated, original);
                const main = row.children[0];
                const source = row.children[1];
                verify(main.lineCount > 1 && source.lineCount > 1);
                verify(source.y >= main.y + main.height);
                verify(source.y + source.height <= row.height + 1);
            }
            insideCover(column);
            insideCover(view);
            mouseDrag(view.itemAtIndex(1).children[1], 20, 8, 0, -90, Qt.LeftButton, Qt.NoModifier, 10);
            verify(view.contentY > view.originY);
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
            settings.saved = {translateLyrics: true};
            expectRequest("First").finish("not JSON");
            expectRequest("Second").finish("", 22);
            expectRequest("Third").finish("", 22);
            compare(widget.displayText, "First");
            compare(ProcessLog.current, null);
            compare(ProcessLog.starts, 3);
            LyricsService.controller = {synced: false, plainLines: ["Restored"]};
            expectRequest("Restored").finish('[[["已恢复"]]]');
            compare(widget.displayText, "已恢复");
        }

        function test_translationMissingCurl() {
            ProcessLog.failToStart = true;
            LyricsService.controller = {synced: false, plainLines: ["Original", "Skipped"]};
            settings.saved = {translateLyrics: true};
            tryCompare(ProcessLog, "starts", 1);
            compare(widget.displayText, "Original");
            compare(widget.activeTranslation, null);
        }

        function test_translationSourceReplaced() {
            const controller = loadTimedLyrics([{t: 0, x: "Before"}, {t: 6, x: "Skipped"}]);
            settings.saved = {translateLyrics: true};
            const previous = expectRequest("Before");
            controller.lines = controller.prepareLines([{t: 0, x: "After"}], {});
            verify(!previous.running);
            previous.finish('[[["过期"]]]');
            expectRequest("After").finish('[[["更新"]]]');
            compare(widget.displayText, "更新");
            checkPopupLine(body.children[0], "更新", "After");
            controller.plainLines = ["Plain"];
            controller.synced = false;
            expectRequest("Plain").finish('[[["纯文本"]]]');
            compare(widget.displayText, "纯文本");
            checkPopupLine(body.children[0], "纯文本", "Plain");
            compare(ProcessLog.starts, 3);
        }

        function test_translationSwitchPlayer() {
            LyricsService.controller = {player: player, synced: false, plainLines: ["Shared", "Old"]};
            settings.saved = {translateLyrics: true};
            const pending = expectRequest("Shared");
            MprisController.activePlayer = secondPlayer;
            verify(!pending.running);
            pending.finish('[[["旧译文"]]]');
            wait(0); // Process queued Qt.callLater callbacks before the new lyrics arrive.
            compare(ProcessLog.starts, 1);
            LyricsService.controller = {player: secondPlayer, synced: false, plainLines: ["Shared"]};
            const next = expectRequest("Shared");
            compare(widget.displayText, "Shared");
            next.finish('[[["新译文"]]]');
            compare(widget.displayText, "新译文");
            compare(ProcessLog.starts, 2);
        }

        function test_translationPrivacy() {
            LyricsService.controller = {synced: false, plainLines: ["Local", "Ignored"]};
            settings.saved = {translateLyrics: "false"};
            wait(0);
            compare(ProcessLog.starts, 0);
            LyricsService.allowed = false;
            settings.saved = {translateLyrics: true, onlyWhenPlaying: true};
            wait(0);
            compare(ProcessLog.starts, 0);
            player.isPlaying = false;
            LyricsService.allowed = true;
            wait(0);
            compare(ProcessLog.starts, 0);
            player.isPlaying = true;
            const pending = expectRequest("Local");
            settings.saved = {translateLyrics: false};
            verify(!pending.running);
            pending.finish('[[["过期"]]]');
            compare(widget.displayText, "Local");
            compare(ProcessLog.starts, 1);
        }

        function test_layout_data() {
            return [
                {tag: "one", width: 388, radius: 24, count: 1},
                {tag: "wrapped", width: 290, radius: 28, count: 5},
                {tag: "long", width: 388, radius: 32, count: 120},
                {tag: "large_radius", width: 336, radius: 56, count: 90},
                {tag: "square", width: 388, radius: 0, count: 40}
            ];
        }

        function test_layout(data) {
            popup.width = data.width;
            Theme.windowRadius = data.radius;
            const lines = Array.from({length: data.count}, (_, i) => ({x: ("测试文本 " + i + " ").repeat(9)}));
            LyricsService.controller = {synced: true, activeIndex: 0, lines: lines};
            tryCompare(view, "count", data.count);
            // Instantiate the wrapped last row before scrolling to its measured bottom.
            view.positionViewAtIndex(data.count - 1, ListView.Visible);
            tryVerify(() => !!view.itemAtIndex(data.count - 1));
            verify(waitForPolish(popup.Window.window));
            view.positionViewAtEnd();
            verify(waitForPolish(popup.Window.window));
            verify(view.clip && view.height > 0 && view.height <= 360);
            const last = view.itemAtIndex(data.count - 1);
            verify(view.atYEnd && !!last, "scroll did not reach the last row");
            verify(last.mapToItem(view, 0, last.height).y <= view.height + 1, "last row clipped");
            compare(cover.height, popup.item.implicitHeight);
            insideCover(column);
            insideCover(view);
            const title = header.children[0];
            verify(buttons[0].mapToItem(header, 0, 0).x > title.x + title.width);
            for (const button of buttons)
                insideCover(button);
        }

        function test_replacingLongLyrics() {
            LyricsService.controller = {synced: false, plainLines: Array(90).fill("测试行")};
            tryCompare(view, "height", 360);
            view.positionViewAtEnd();
            LyricsService.controller = {synced: false, plainLines: ["短行"]};
            tryCompare(view, "count", 1);
            tryVerify(() => view.height > 0 && view.height < 360);
            verify(waitForPolish(popup.Window.window));
            compare(widget.lyricLine, "短行");
            verify(view.itemAtIndex(0).mapToItem(view, 0, 0).y >= 0);
            insideCover(view);
        }

        function test_lyricsAndFallback() {
            LyricsService.controller = {synced: true, activeIndex: 1, lines: [{x: "第一行"}, {x: "第二行\n翻译"}]};
            compare(widget.displayText, "第二行 / 翻译");
            LyricsService.controller = {synced: false, plainLines: ["", "  非同步歌词  "]};
            compare(widget.displayText, "非同步歌词");
            LyricsService.controller = {state: "none", synced: false, plainLines: []};
            compare(widget.displayText, player.trackTitle);
            settings.saved = {showFallbackTitle: false};
            verify(!widget.shouldDisplay);
        }

        function test_error() {
            LyricsService.controller = {state: "error", synced: false, plainLines: []};
            tryCompare(view, "count", 0);
            verify(waitForPolish(popup.Window.window));
            verify(body.children[1].visible);
            insideCover(body.children[1]);
        }

        function art(color) {
            const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="' + color + '"/></svg>';
            return "data:image/svg+xml," + encodeURIComponent(svg);
        }

        function test_cover() {
            const height = popup.height;
            TrackArtService.resolvedArtUrl = art("red");
            tryCompare(cover, "visible", true);
            TrackArtService.ready = false;
            tryCompare(cover, "visible", false);
            compare(popup.height, height);
            TrackArtService.resolvedArtUrl = art("blue");
            TrackArtService.ready = true;
            tryCompare(cover, "artUrl", art("blue"));
            tryCompare(cover, "visible", true);
            TrackArtService.resolvedArtUrl = "";
            tryCompare(cover, "visible", false);
            compare(popup.height, height);
            verify(column.visible && view.height > 0);
        }

        function test_coverWhileSwitchingPlayers() {
            TrackArtService.resolvedArtUrl = art("green");
            tryCompare(cover, "visible", true);
            MprisController.activePlayer = null;
            tryCompare(cover, "visible", false);
            compare(cover.artUrl, "");
            TrackArtService.resolvedArtUrl = art("blue");
            MprisController.activePlayer = secondPlayer;
            tryCompare(cover, "visible", true);
            compare(cover.artUrl, art("blue"));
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
            verify(!buttons[2].enabled && column.detailsText.startsWith(secondPlayer.trackTitle));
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
            verify(!widget.shouldDisplay);
            compare(LyricsService.refs, 0);
            MprisController.activePlayer = player;
            verify(buttons[0].enabled && buttons[1].enabled && buttons[2].enabled);
            compare(LyricsService.refs, 1);
        }

        function test_pauseAndResume() {
            mouseClick(buttons[1]);
            verify(widget.shouldDisplay);
            compare(LyricsService.refs, 1);
            settings.saved = {onlyWhenPlaying: true};
            verify(!widget.shouldDisplay);
            compare(LyricsService.refs, 0);
            mouseClick(buttons[1]);
            verify(widget.shouldDisplay);
            compare(LyricsService.refs, 1);
        }

        function test_iconToggle() {
            const toggle = Array.from(settings.children).find(child => child.settingKey === "showIcon");
            tryCompare(toggle, "isInitialized", true);
            const widthOn = horizontal.implicitWidth;
            const heightOn = vertical.implicitHeight;
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "showIcon", false);
            tryVerify(() => horizontal.implicitWidth < widthOn && vertical.implicitHeight < heightOn);
            compare(vertical.implicitWidth, vertical.item.children[0].children[1].implicitWidth);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "showIcon", true);
            tryCompare(horizontal, "implicitWidth", widthOn);
            tryCompare(vertical, "implicitHeight", heightOn);
        }
    }
}
