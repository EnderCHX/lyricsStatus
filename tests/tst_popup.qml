import QtQuick
import QtTest
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Common
import qs.DCommon.Common
import qs.Services

Item {
    width: 900
    height: 950

    LyricsStatusSettings {
        id: settings
        x: 450
        width: 420
        Component.onCompleted: pluginService = PluginService
    }
    LyricsStatus { id: widget; z: 1; pluginService: PluginService }
    Loader { id: horizontal; sourceComponent: widget.horizontalBarPill }
    Loader { id: vertical; sourceComponent: widget.verticalBarPill }
    Loader { id: popup; y: 80; width: widget.popoutWidth - 32; sourceComponent: widget.popoutContent }
    MprisPlayer { id: secondPlayer; isPlaying: false; canGoNext: false; trackTitle: "第二个播放器"; identity: "浏览器" }
    component PlaybackStream: QtObject {
        required property int nodeId
        readonly property int id: nodeId
        required property string name
        property var properties: ({})
        property bool isSink: true
        readonly property bool isStream: true
        readonly property bool audio: true
        property real level: 0
        property var levels: null
    }
    PlaybackStream { id: music; nodeId: 92; name: "音乐播放器" }
    PlaybackStream { id: browser; nodeId: 94; name: "浏览器" }
    Component { id: streamFactory; PlaybackStream {} }
    QtObject {
        id: headphones
        property bool isSink: true
        property bool isStream: false
        property bool audio: true
        property var properties: ({"object.serial": "782"})
        property string name: "无线耳机"
        property string icon: "headset"
        property real level: 0
    }
    Component {
        id: outputFactory
        QtObject {
            required property string name
            required property var properties
            property bool isSink: true
            property bool isStream: false
            property bool audio: true
        }
    }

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
        readonly property var horizontalBlock: horizontal.item.children[0].children[1]
        readonly property var verticalBlock: vertical.item.children[0].children[1]
        readonly property var horizontalViewport: horizontalBlock.children[0]
        readonly property var verticalViewport: verticalBlock.children[0]
        readonly property var horizontalLabel: horizontalViewport.children[0].children[0]
        readonly property var verticalLabel: verticalViewport.children[0].children[0]
        readonly property var horizontalWaveform: horizontalBlock.children[1]
        readonly property var verticalWaveform: verticalBlock.children[1]
        readonly property var cover: popup.item?.children[0]
        readonly property var column: popup.item?.children[1]
        readonly property var header: column?.children[0]
        readonly property var artworkSlot: header?.children[0]
        readonly property var albumArt: artworkSlot?.children[0]
        readonly property var followButton: artworkSlot?.children[1]
        readonly property var trackInfo: header?.children[1]
        readonly property var titleLabel: trackInfo?.children[0]
        readonly property var artistLabel: trackInfo?.children[1]
        readonly property var transport: header?.children[2]
        readonly property var sourceButton: transport?.children[0]
        readonly property var buttons: Array.from(transport?.children ?? []).slice(1, -1)
        readonly property var deviceButton: transport?.children[4]
        readonly property var progress: column?.children[1]
        readonly property var seekbar: progress?.item
        readonly property var emptyLabel: column?.children[column.children.length - 2]
        readonly property var view: column?.children[column.children.length - 1]

        function initTestCase() {
            // DCommon's spring animations normally use Quickshell's native solver.
            Style.settings = {reduceMotion: true};
        }

        function stream(id, name, props = {}) {
            return createTemporaryObject(streamFactory, widget, {nodeId: id, name, properties: props});
        }

        function link(source, target, state = PwLinkState.Active) {
            return {source, target, state};
        }

        function init() {
            failOnWarning(/.*/);
            PopoutManager.current?.close();
            widget.surfaceContext = null;
            widget.visible = true;
            widget.axis = null;
            widget.barConfig = null;
            widget.parentScreen = null;
            MediaOptions.waveProgress = false;
            SettingsData.audioVisualizerEnabled = false;
            PluginService.saved = {};
            tryCompare(AudioService, "monitors", 0);
            AudioService.pipewireReady = true;
            music.levels = null;
            music.level = browser.level = 0;
            AudioService.output.levels = null;
            AudioService.output.level = 0;
            headphones.level = 0;
            AudioService.sink = AudioService.output;
            AudioService.outputs = [AudioService.output, headphones];
            AudioService.selections = 0;
            Pipewire.nodes.values = [music, browser, AudioService.output, headphones];
            Pipewire.links.values = [link(music, AudioService.output), link(browser, headphones)];
            Proc.moves = [];
            LyricsService.allowed = true;
            DMSService.isConnected = false;
            DMSService.reads = [];
            DMSService.ownerQueries = [];
            player.dbusName = "";
            player.desktopEntry = "";
            secondPlayer.dbusName = "";
            ProcessLog.starts = 0;
            ProcessLog.failToStart = false;
            player.trackTitle = "测试曲目";
            player.trackArtist = "测试歌手";
            player.canPlay = player.canSeek = true;
            player.lengthSupported = player.positionSupported = true;
            player.length = 180;
            player.rate = 1;
            player.position = player.playCalls = 0;
            player.skipped = 0;
            secondPlayer.skipped = 0;
            secondPlayer.position = secondPlayer.playCalls = 0;
            secondPlayer.isPlaying = false;
            secondPlayer.stopped = false;
            secondPlayer.identity = "浏览器";
            player.isPlaying = player.canGoPrevious = player.canTogglePlaying = player.canGoNext = true;
            MprisController.activePlayer = player;
            player.positionChanged();
            MprisController.availablePlayers = [player, secondPlayer];
            MprisController.selections = 0;
            Theme.windowRadius = 24;
            Theme.reduceMotion = false;
            popup.width = widget.popoutWidth - 32;
            TrackArtService.ready = true;
            TrackArtService.resolvedArtUrl = "";
            LyricsService.controller = {player, synced: true, lines: [{t: 0, x: "测试"}]};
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

        function loadEmbeddedLyrics(text) {
            // With no searchable metadata DMS falls back to the player's xesam:asText.
            const controller = createTemporaryObject(controllerFactory, widget);
            controller.embeddedText = text;
            controller.enabled = true;
            controller.request();
            compare(controller.state, "ready");
            verify(!controller.synced && !controller.canSeekLines);
            LyricsService.controller = controller;
            verify(waitForPolish(popup.Window.window));
            return controller;
        }

        function test_embeddedLrc() {
            player.isPlaying = false;
            player.position = 29.45;
            const controller = loadEmbeddedLyrics("[00:00.00]开头\r\n[00:29.46]テスト\r\n[01:03.50]第三行");
            compare(view.count, 3);
            compare(widget.displayText, "开头");
            checkPopupLine(view.itemAtIndex(1), "テスト");
            player.position = 29.46;
            compare(widget.activeLine, 1);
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
            compare(widget.activeLine, 1);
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
            compare(widget.activeLine, -1);
            wait(160);
            compare(widget.activeLine, -1);
            player.isPlaying = true;
            tryCompare(widget, "activeLine", 0, 1000);
            compare(widget.displayText, "第一行");
            tryCompare(widget, "activeLine", 1, 1000);
            player.position = 16;
            compare(widget.activeLine, 2);
            player.position = 3;
            compare(widget.activeLine, 1);
            controller.receive(controller.serial, {result: {
                found: true, synced: [{t: 0, x: "提供方"}], plain: "[00:02]另一行"
            }}, false, null);
            tryCompare(view, "count", 1);
            compare(widget.displayText, "提供方");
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
            compare(widget.displayText, "示例 45");
            verify(!player.isPlaying);
            player.position = 119;
            tryVerify(() => centered(59));
            player.position = 0;
            tryVerify(firstAtTop);
        }

        function test_externalSeekAtTrackStart() {
            const controller = loadTimedLyrics(Array.from({length: 60}, (_, i) => ({t: 3 * i, x: "测试行 " + i})));
            // On a track switch within one player, DMS distrusts large initial positions.
            controller.positionTrusted = false;
            player.position = 0.4;
            tryVerify(firstAtTop);
            player.position = 63.5;
            tryCompare(widget, "activeLine", 21, 500);
            tryVerify(() => centered(21));
            compare(horizontalLabel.text, "测试行 21");
            compare(verticalLabel.text, "测试行 21");
            compare(player.position, 63.5);
            compare(player.playCalls, 0);
            verify(!controller.positionTrusted);
            player.position = 9.5;
            tryCompare(widget, "activeLine", 3, 500);
            controller.positionTrusted = true;
            controller.reanchor();
            controller.activeIndex = 7;
            compare(widget.activeLine, 3);
        }

        function positionRead() {
            const count = DMSService.reads.length;
            const timer = findChild(widget, "lyricPositionCheck");
            verify(timer.running);
            timer.triggered();
            compare(DMSService.reads.length, count + 1);
            const read = DMSService.reads.pop();
            compare(read.name, player.dbusName);
            return read.callback;
        }

        function test_externalSeekBeforeLyricsReady() {
            const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 30, x: "中间"}]);
            controller.positionTrusted = false;
            controller.settling = true;
            player.position = 38;
            controller.settling = false;
            // A position notification while lyrics load must survive the source change.
            compare(widget.activeLine, 1);
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            positionRead()({result: {value: 38000000}});
            compare(widget.activeLine, 1);
            compare(player.position, 38);
            verify(!controller.positionTrusted);
        }

        function test_externalSeekWithoutNotification() {
            loadEmbeddedLyrics("[00:00]开头\n[00:30]中间\n[01:00]最后");
            player.position = 1;
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            positionRead()({result: {value: 64000000}});
            compare(widget.activeLine, 0);
            positionRead()({result: {value: 64250000}});
            compare(widget.displayText, "最后");
            compare(player.position, 1);
            fuzzyCompare(seekbar.value, 64.25 / 180, 0.001);
            for (let i = 0; i < 60; i++)
                MprisController.refreshPosition(player);
            compare(DMSService.reads.length, 0);
            compare(player.playCalls, 0);
            const delayed = positionRead();
            compare(widget.activeLine, 2);
            player.position = 31;
            delayed({result: {value: 64500000}});
            compare(widget.activeLine, 1);
            fuzzyCompare(seekbar.value, 31 / 180, 0.001);
            const paused = positionRead();
            player.isPlaying = false;
            paused({result: {value: 65000000}});
            verify(findChild(widget, "lyricPositionCheck").running);
            compare(DMSService.reads.length, 0);
            compare(widget.activeLine, 1);
            compare(player.playCalls, 0);
        }

        function test_externalSeekProviderWithoutNotification() {
            const controller = loadTimedLyrics([{t: 0, x: "首句"}, {t: 40, x: "末句"}]);
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            verify(controller.positionTrusted);
            positionRead()({result: {value: 47500000}});
            compare(widget.activeLine, 0);
            positionRead()({result: {value: 47800000}});
            compare(widget.displayText, "末句");
            compare(controller.activeIndex, 0);
            compare(player.position, 0);
            player.position = 14;
            tryCompare(widget, "activeLine", 0);
            positionRead()({result: {value: 14100000}});
            positionRead()({result: {value: 120850000}});
            compare(widget.activeLine, 1);
            fuzzyCompare(seekbar.value * 180, 120.85, 0.01);
            controller.activeIndex = 0;
            controller.positionTrusted = false;
            controller.reanchor();
            compare(widget.activeLine, 1);
            positionRead()({result: {value: 13850000}});
            compare(widget.activeLine, 0);
            fuzzyCompare(seekbar.value * 180, 13.85, 0.01);
            compare(player.position, 14);
            compare(player.playCalls, 0);
        }

        function test_externalSeekStaleSamples() {
            const controller = loadEmbeddedLyrics("[00:00]旧开头\n[00:30]旧末行");
            player.position = 5;
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            positionRead()({error: "offline"});
            for (const value of [-1, NaN, 999000000, 65000000, 65000000])
                positionRead()({result: {value}});
            compare(widget.activeLine, 0);
            const delayed = positionRead();
            player.trackChanged();
            controller.plainLines = ["[00:00]新开头", "[00:10]新末行"];
            delayed({result: {value: 65250000}});
            compare(widget.displayText, "新开头");
            positionRead()({result: {value: 65500000}});
            compare(widget.displayText, "新开头");
            controller.plainLines = ["纯文本"];
            // The visible seek bar still needs position even without timed lyrics.
            verify(findChild(widget, "lyricPositionCheck").running);
            popup.active = false;
            try {
                verify(!findChild(widget, "lyricPositionCheck").running);
            } finally {
                popup.active = true;
            }
            compare(DMSService.reads.length, 0);
            compare(widget.displayText, "纯文本");
        }

        function test_externalSeekBuffering() {
            loadEmbeddedLyrics("[00:00]开头\n[00:30.90]中间\n[02:00]最后");
            player.position = 42;
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            positionRead()({result: {value: 42200000}});
            // The player jumps, keeps reporting Playing and buffers at exactly
            // the new position without sending Seeked or PropertiesChanged.
            for (const value of [136622000, 136622000, 30778000, 30778000]) {
                positionRead()({result: {value}});
                fuzzyCompare(seekbar.value * 180, value / 1e6, 0.01);
            }
            wait(180);
            compare(widget.activeLine, 0);
            fuzzyCompare(seekbar.value * 180, 30.778, 0.01);
            compare(player.position, 42);
            compare(player.playCalls, 0);
        }

        function test_externalSeekSubsecond() {
            loadEmbeddedLyrics("[00:00]开头\n[00:30.90]中间\n[02:00]最后");
            player.position = 31.15;
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            compare(widget.activeLine, 1);
            positionRead()({result: {value: 30500000}});
            compare(widget.activeLine, 0);
            fuzzyCompare(seekbar.value * 180, 30.5, 0.01);
            positionRead()({result: {value: 30920000}});
            compare(widget.activeLine, 1);
            compare(horizontalLabel.text, "中间");
            compare(verticalLabel.text, "中间");
            compare(player.position, 31.15);
        }

        function test_externalSeekPaused() {
            player.isPlaying = false;
            player.position = 120;
            loadEmbeddedLyrics("[00:00]开头\n[00:30]中间\n[01:00]最后");
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            positionRead()({result: {value: 35000000}});
            compare(widget.activeLine, 1);
            compare(seekbar.value, 35 / 180);
            mousePress(progress, progress.width / 2, 2);
            positionRead()({result: {value: 19000000}});
            compare(widget.activeLine, 0);
            compare(seekbar.value, 0.5);
            compare(player.position, 120);
            const delayed = positionRead();
            mouseRelease(progress, progress.width / 2, 2);
            delayed({result: {value: 19000000}});
            compare(widget.activeLine, 2);
            compare(player.position, 90);
            // A fresh remote position takes precedence over the released drag preview.
            positionRead()({result: {value: 22000000}});
            compare(widget.activeLine, 0);
            compare(seekbar.value, 22 / 180);
            verify(!player.isPlaying);
            compare(player.playCalls, 0);
        }

        function test_externalSeekNoLyrics() {
            LyricsService.controller = null;
            player.position = 43;
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            positionRead()({result: {value: 43000000}});
            positionRead()({result: {value: 120000000}});
            fuzzyCompare(seekbar.value * 180, 120, 0.01);
            const delayed = positionRead();
            const timer = findChild(widget, "lyricPositionCheck");
            timer.triggered();
            compare(DMSService.reads.length, 0); // Don't queue a second read while the player is busy.
            secondPlayer.position = 55;
            MprisController.activePlayer = secondPlayer;
            delayed({result: {value: 120300000}});
            compare(seekbar.value, 55 / 180);
            verify(!timer.running);
            compare(player.position, 43);
            compare(secondPlayer.position, 55);
        }

        function test_externalSeekBarOnly() {
            const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 50, x: "末行"}]);
            popup.active = false;
            try {
                player.position = 44;
                player.dbusName = "org.mpris.MediaPlayer2.fixture";
                DMSService.isConnected = true;
                positionRead()({result: {value: 44000000}});
                positionRead()({result: {value: 88000000}});
                compare(widget.activeLine, 1);
                compare(controller.activeIndex, 0);
                compare(horizontalLabel.text, "末行");
                compare(verticalLabel.text, "末行");
            } finally {
                popup.active = true;
            }
            fuzzyCompare(seekbar.value * 180, 88, 0.1);
            compare(player.position, 44);
        }

        function test_positionPolling() {
            loadEmbeddedLyrics("[00:00]开头\n[01:00]最后");
            player.position = 45;
            player.dbusName = "org.mpris.MediaPlayer2.fixture";
            DMSService.isConnected = true;
            // Let the real timer run, with no PositionChanged signal at all.
            tryVerify(() => DMSService.reads.length === 1, 600);
            DMSService.reads.pop().callback({result: {value: 45000000}});
            tryVerify(() => DMSService.reads.length === 1, 600);
            DMSService.reads.pop().callback({result: {value: 136622000}});
            compare(widget.activeLine, 1);
            fuzzyCompare(seekbar.value * 180, 136.622, 0.01);
            const old = positionRead();
            DMSService.isConnected = false;
            old({result: {value: 4000000}});
            compare(widget.activeLine, 1);
            verify(!findChild(widget, "lyricPositionCheck").running);
            compare(player.position, 45);
        }

        function test_clockRateAndPause() {
            const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 42.6, x: "第二句"}, {t: 43.4, x: "第三句"}]);
            player.position = 42;
            player.rate = 2;
            tryCompare(widget, "activeLine", 1, 450);
            player.isPlaying = false;
            const paused = seekbar.value;
            wait(200);
            compare(seekbar.value, paused);
            compare(widget.activeLine, 1);
            controller.activeIndex = 0;
            player.isPlaying = true;
            tryCompare(widget, "activeLine", 2, 550);
            compare(player.position, 42);
        }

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
                const row = view.itemAtIndex(widget.activeLine);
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
                checkFill(view.itemAtIndex(widget.activeLine).children[0], fraction);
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
            verify(main.value && toggle.value && widget.karaoke);
            compare(PluginService.writes, 0);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "karaoke", false);
            verify(!main.value && !label.sweeping && !horizontalLabel.sweeping);
            compare(label.color, Theme.primary);
            compare(horizontalLabel.color, Theme.widgetTextColor);
            rightClickWidget();
            mouseClick(main, 12, 12);
            tryCompare(widget, "karaoke", true);
            checkFill(label, 0.5);
            Theme.reduceMotion = true;
            verify(!label.sweeping && !verticalLabel.sweeping);
            compare(label.color, Theme.primary);
            Theme.reduceMotion = false;
            checkFill(horizontalLabel, 0.5);
            compare(PluginService.writes, 2);
        }

        function test_embeddedLrcFormat() {
            player.isPlaying = false;
            loadEmbeddedLyrics("\uFEFF[ti:示例]\n[ar:测试]\n\n[00:30][0:02.5]重复\n[00:12.345]原文\n[00:12.345]译文\n[offset:+100]");
            compare(view.count, 3);
            compare(widget.activeLine, -1);
            checkPopupLine(view.itemAtIndex(0), "重复");
            checkPopupLine(view.itemAtIndex(1), "原文 / 译文");
            checkPopupLine(view.itemAtIndex(2), "重复");
            for (const [index, seconds] of [2.4, 12.245, 29.9].entries()) {
                mouseClick(view.itemAtIndex(index));
                compare(player.position, seconds);
                compare(widget.activeLine, index);
            }
        }

        function test_embeddedPlainText() {
            for (const text of ["纯文本", "[00:65.00]无效秒数", "[00:10]只有一行带时间\n普通行", "[ar:正文]", "[00:00.00]"]) {
                loadEmbeddedLyrics(text);
                compare(widget.activeLine, -1);
                compare(widget.displayText, text.split("\n")[0]);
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
            compare(widget.displayText, "第一行");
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
            compare(widget.displayText, "新行");
            controller.plainLines = ["正文"];
            compare(widget.activeLine, -1);
            compare(widget.displayText, "正文");
            player.position = 30;
            compare(widget.activeLine, -1);
            controller.plainLines = ["[00:00]开始", "[00:20]结束"];
            compare(widget.displayText, "结束");
            LyricsService.controller = null;
            compare(widget.activeLine, -1);
            compare(widget.displayText, player.trackTitle);
        }

        function test_embeddedLrcTranslation() {
            player.position = 22;
            const controller = loadEmbeddedLyrics("[00:00]First\n[00:20]Second");
            PluginService.saved = {translateLyrics: true};
            expectRequest("Second").finish('[[["第二行"]]]');
            compare(widget.displayText, "第二行");
            const previous = expectRequest("First");
            controller.plainLines = ["[00:01.00]New"];
            verify(!previous.running);
            previous.finish('[[["旧翻译"]]]');
            expectRequest("New").finish('[[["新翻译"]]]');
            tryCompare(view, "count", 1);
            compare(widget.displayText, "新翻译");
            verify(waitForPolish(popup.Window.window));
            checkPopupLine(view.itemAtIndex(0), "新翻译", "New");
            mouseClick(view.itemAtIndex(0).children[1]);
            compare(player.position, 1);
        }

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
            compare(widget.lyricLine, "测试行 " + index);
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

        function centered(index) {
            const row = view.itemAtIndex(index);
            return !!row && row.highlighted && Math.abs(row.mapToItem(popup, 0, row.height / 2).y - popup.height / 2) <= 1;
        }

        function firstAtTop() {
            const first = view.itemAtIndex(0);
            return !!first && view.atYBeginning && Math.abs(first.mapToItem(view, 0, 0).y) <= 1;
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
            tryCompare(widget, "activeLine", 33);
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

        function control(page, key) {
            return Array.from(page.content).find(child => child.settingKey === key);
        }

        function dialogContents(dialog) {
            const panel = dialog.item.children[0].children[0].item;
            const scroll = panel.children[panel.children.length - 1];
            const loader = Array.from(scroll.contentItem.children).find(child => child instanceof Loader);
            return {panel, scroll, page: loader.item, loader};
        }

        function selectChoice(page, key, label) {
            const group = control(page, key);
            const button = Array.from(group.children).find(child => child.text === label);
            verify(!!button && button.visible);
            mouseClick(button);
            tryCompare(button, "checked", true);
        }

        function test_lyricAlignment() {
            const group = control(settings, "lyricAlignment");
            compare(group.currentIndex, 0);
            compare(view.itemAtIndex(0).children[0].horizontalAlignment, Text.AlignLeft);
            PluginService.saved = {lyricAlignment: "invalid", translateLyrics: true};
            compare(group.currentIndex, 0);
            compare(view.itemAtIndex(0).children[0].horizontalAlignment, Text.AlignLeft);
            loadTimedLyrics([{t: 0, x: "First"}, {t: 12, x: "First"}]);
            expectRequest("First").finish('[[["第一句"]]]');
            verify(waitForPolish(popup.Window.window));
            for (const [label, value, alignment] of [
                ["居中", "center", Text.AlignHCenter],
                ["右对齐", "right", Text.AlignRight],
                ["左对齐", "left", Text.AlignLeft]
            ]) {
                selectChoice(settings, "lyricAlignment", label);
                compare(PluginService.saved.lyricAlignment, value);
                for (const row of [view.itemAtIndex(0), view.itemAtIndex(1)]) {
                    checkPopupLine(row, "第一句", "First");
                    for (const text of row.children)
                        compare(text.effectiveHorizontalAlignment, alignment);
                }
                compare(horizontalLabel.horizontalAlignment, Text.AlignLeft);
                compare(verticalLabel.horizontalAlignment, Text.AlignHCenter);
                verify(waitForPolish(popup.Window.window));
                mouseClick(view.itemAtIndex(1).children[1]);
                compare(player.position, 12);
                mouseClick(view.itemAtIndex(1).children[0]);
                compare(player.position, 12);
                mouseClick(view.itemAtIndex(0));
                compare(player.position, 0.1);
            }
            compare(ProcessLog.starts, 1);
            LyricsService.controller = {synced: false, plainLines: ["纯文本"]};
            selectChoice(settings, "lyricAlignment", "右对齐");
            verify(waitForPolish(popup.Window.window));
            compare(view.itemAtIndex(0).children[0].horizontalAlignment, Text.AlignRight);
            verify(!view.itemAtIndex(0).highlighted);
        }

        function checkLineStyle(index, style, active) {
            const row = view.itemAtIndex(index);
            verify(!!row);
            compare(row.highlighted, active);
            const label = row.children[0];
            compare(label.font.pixelSize, style.size);
            compare(label.font.family, style.family);
            compare(label.font.weight, active ? Font.DemiBold : Font.Normal);
            compare(label.sweeping ? label.sungColor : label.color, Qt.color(style.color));
        }

        function test_lyricStylePlayback() {
            player.isPlaying = false;
            const fonts = Qt.fontFamilies();
            const past = {size: 12, color: "#987654", family: fonts[0]};
            const current = {size: 27, color: "#abcdef", family: fonts[1]};
            const next = {size: 19, color: "#123456", family: fonts[2]};
            const originalBarFont = horizontalLabel.font.family;
            PluginService.saved = {playedLyricStyle: past, currentLyricStyle: current, upcomingLyricStyle: next};
            const controller = loadTimedLyrics([{t: 5, x: "重复"}, {t: 15, x: "重复"}, {t: 45, x: "重复"}]);
            compare(controller.activeIndex, -1);
            for (let i = 0; i < 3; ++i)
                checkLineStyle(i, next, false);
            verify(controller.seekToLine(1));
            checkLineStyle(0, past, false);
            checkLineStyle(1, current, true);
            checkLineStyle(2, next, false);
            verify(!player.isPlaying);
            verify(controller.seekToLine(2));
            checkLineStyle(1, past, false);
            checkLineStyle(2, current, true);
            verify(controller.seekToLine(0));
            checkLineStyle(0, current, true);
            checkLineStyle(1, next, false);
            for (const label of [horizontalLabel, verticalLabel]) {
                compare(label.font.pixelSize, Theme.barTextSize());
                compare(label.font.family, originalBarFont);
                compare(label.normalColor, Theme.widgetTextColor);
            }
            LyricsService.controller = {synced: false, activeIndex: 1, plainLines: ["第一句", "第二句"]};
            tryCompare(view, "count", 2);
            verify(waitForPolish(popup.Window.window));
            checkLineStyle(0, next, false);
            checkLineStyle(1, next, false);
        }

        function test_lyricStyleFallback() {
            const defaultFamily = view.itemAtIndex(0).children[0].font.family;
            PluginService.writes = 0;
            PluginService.saved = {
                playedLyricStyle: false,
                currentLyricStyle: {size: 0, color: "invalid", family: "Missing font 123456"},
                upcomingLyricStyle: {size: 500, color: {}, family: 100}
            };
            player.position = 10;
            loadTimedLyrics([{t: 0, x: "甲"}, {t: 10, x: "乙"}, {t: 20, x: "丙"}]);
            tryCompare(view, "count", 3);
            verify(waitForPolish(popup.Window.window));
            const oldSize = Theme.fontSizeLarge;
            const oldColor = Theme.primary;
            try {
                Theme.fontSizeLarge = 21;
                Theme.primary = "#012345";
                checkLineStyle(1, {size: 21, color: "#012345", family: defaultFamily}, true);
                for (const i of [0, 2])
                    checkLineStyle(i, {size: Theme.fontSizeMedium, color: Theme.surfaceText.toString(), family: defaultFamily}, false);
                compare(PluginService.writes, 0);
            } finally {
                Theme.fontSizeLarge = oldSize;
                Theme.primary = oldColor;
            }
        }

        function test_lyricPreviewMatchesPopup() {
            // The settings page can load in a different QML context from the widget.
            const editor = findChild(settings, "lyricStyleEditor");
            const group = findChild(editor, "lyricStates");
            const preview = findChild(editor, "lyricPreview");
            player.position = 10;
            loadTimedLyrics([{t: 0, x: "甲"}, {t: 10, x: "乙"}, {t: 20, x: "丙"}]);
            tryCompare(view, "count", 3);
            verify(waitForPolish(popup.Window.window));
            PluginService.writes = 0;
            try {
                for (const style of [{}, {size: 9, color: "invalid", family: "Missing font 123456"},
                                     {size: 10, color: "#2288ff", family: Qt.fontFamilies()[0]},
                                     {size: 48, color: "#cc77ffaa"}, {size: 49, family: {}}]) {
                    PluginService.saved = {playedLyricStyle: style, currentLyricStyle: style, upcomingLyricStyle: style};
                    for (let i = 0; i < 3; ++i) {
                        group.selectItem(i);
                        const label = view.itemAtIndex(i).children[0];
                        compare(preview.font.pixelSize, label.font.pixelSize);
                        compare(preview.font.family, label.font.family);
                        compare(preview.font.weight, label.font.weight);
                        compare(preview.color, label.sweeping ? label.sungColor : label.color);
                    }
                }
                compare(PluginService.writes, 0);
            } finally {
                group.selectItem(1);
            }
        }

        function test_lyricStyleTranslatedLayout() {
            player.isPlaying = false;
            popup.width = 290;
            const controller = loadTimedLyrics(Array.from({length: 60}, (_, i) => ({t: i * 2, x: "Example"})));
            verify(controller.seekToLine(30));
            tryVerify(() => centered(30));
            PluginService.saved = {translateLyrics: true};
            expectRequest("Example").finish('[[["测试歌词文本"]]]');
            tryVerify(() => centered(30) && view.itemAtIndex(30).children[1].visible);
            const row = view.itemAtIndex(30);
            const before = row.height;
            const style = {size: 48, color: "#ccff2211", family: Qt.fontFamilies()[0]};
            PluginService.savePluginData(widget.pluginId, "currentLyricStyle", style);
            tryVerify(() => row.height > before && centered(30));
            checkLineStyle(30, style, true);
            checkPopupLine(row, "测试歌词文本", "Example");
            compare(row.children[1].font.family, style.family);
            compare(row.children[1].sungColor, row.children[0].sungColor);
            PluginService.savePluginData(widget.pluginId, "playedLyricStyle", {size: 10});
            verify(controller.seekToLine(31));
            tryVerify(() => centered(31));
            const previous = view.itemAtIndex(30);
            checkPopupLine(previous, "测试歌词文本", "Example");
            compare(previous.children[0].font.pixelSize, 10);
            compare(previous.children[1].color, Theme.surfaceVariantText);
            compare(ProcessLog.starts, 1);
        }

        function inputColor(field, text) {
            field.forceActiveFocus();
            field.selectAll();
            keyClick(Qt.Key_Backspace);
            field.insertText(text);
            keyClick(Qt.Key_Return);
        }

        function checkBarStyle(style) {
            for (const label of [horizontalLabel, verticalLabel]) {
                compare(label.font.pixelSize, style.size);
                compare(label.font.family, style.family);
                compare(label.font.weight, Font.Medium);
                compare(label.normalColor, Qt.color(style.color));
                if (label.sweeping)
                    compare(label.sungColor, widget.barStyle.customColor ? label.normalColor : Theme.primary);
                else
                    compare(label.color, label.normalColor);
            }
        }

        function test_barLyricStyleDefaults() {
            const family = horizontalLabel.font.family;
            const oldColor = Theme.widgetTextColor;
            const main = control(settings, "barLyricStyle");
            widget.parentScreen = {height: 900, y: 0};
            widget.barConfig = {fontScale: 1.25, maximizeWidgetText: true};
            PluginService.writes = 0;
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const editor = control(dialogContents(PopoutManager.current).page, "barLyricStyle");
            const preview = findChild(editor, "lyricPreview");
            try {
                SettingsData.primaryBar = {fontScale: 1.1};
                compare(main.preview.size, Theme.barTextSize(48, 1.1));
                compare(preview.font.pixelSize, Theme.barTextSize(48, 1.25, true));
                widget.barConfig = {fontScale: 1.2};
                Theme.widgetTextColor = "#123abc";
                for (const style of [undefined, false, {}, {size: 7, color: "#123", family: 123},
                                     {size: 33, color: "red", family: "Missing font 123456"},
                                     {size: 15.5, color: {}, family: []}, {size: "16", color: "#xxxxxxxx"}]) {
                    PluginService.saved = {barLyricStyle: style};
                    checkBarStyle({size: widget.textSize, color: "#123abc", family});
                    compare(preview.font.pixelSize, widget.textSize);
                    compare(preview.font.family, family);
                    compare(preview.font.weight, Font.Medium);
                    compare(preview.color, Theme.widgetTextColor);
                }
                PluginService.saved = {barLyricStyle: {size: 8, color: "#abcdff"}};
                widget.barConfig = null;
                Theme.widgetTextColor = "#543210";
                checkBarStyle({size: 8, color: "#abcdff", family});
                compare(main.preview.size, 8);
                compare(preview.color, horizontalLabel.sungColor);
                compare(PluginService.writes, 0);
            } finally {
                Theme.widgetTextColor = oldColor;
                SettingsData.primaryBar = null;
            }
        }

        function test_barLyricStyleEditor() {
            const originalFont = horizontalLabel.font.family;
            const popupStyle = {size: 25, color: "#456789", family: Qt.fontFamilies()[0]};
            PluginService.saved = {currentLyricStyle: popupStyle};
            PluginService.writes = 0;
            widget.parentScreen = {height: 900, y: 0};
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const dialog = PopoutManager.current;
            const {page, scroll} = dialogContents(dialog);
            const editor = control(page, "barLyricStyle");
            const main = control(settings, "barLyricStyle");
            const slider = findChild(editor, "lyricSize");
            const family = findChild(editor, "lyricFamily");
            const color = findChild(editor, "lyricColor");
            const preview = findChild(editor, "lyricPreview");
            const reset = findChild(editor, "resetLyricStyle");
            const pick = findChild(editor, "pickLyricColor");
            compare(editor.title, "状态栏歌词样式");
            mouseClick(editor, 30, 20);
            verify(waitForPolish(popup.Window.window));
            tryVerify(() => editor.expanded && pick.visible && pick.mapToItem(editor, 0, pick.height).y <= editor.height);
            verify(!findChild(editor, "lyricStates").visible);
            verify(!reset.enabled);
            compare(slider.value, widget.textSize);
            compare(family.currentValue, "跟随主题");
            compare(family.transientSurfaceTracker, dialog.transientSurfaceTracker);
            compare(color.text, Theme.widgetTextColor.toString());
            compare(PluginService.writes, 0);

            slider.forceActiveFocus();
            keyClick(Qt.Key_Right);
            const size = widget.textSize + 1;
            const font = family.options.find(name => Qt.fontFamilies().includes(name) && name !== originalFont);
            verify(!!font);
            family.commitOption(font);
            inputColor(color, "#CC11aAbb");
            const style = {size, family: font, color: "#cc11aabb"};
            compare(PluginService.saved.barLyricStyle, style);
            checkBarStyle(style);
            checkLineStyle(0, popupStyle, true);
            compare(horizontal.item.children[0].children[0].color, Theme.widgetTextColor);
            compare(vertical.item.children[0].children[0].color, Theme.widgetTextColor);
            compare(preview.font.pixelSize, size);
            compare(preview.font.family, font);
            compare(preview.color, horizontalLabel.sungColor);
            compare(main.preview.overrides, style);
            inputColor(color, "#no");
            compare(color.text, style.color);
            compare(PluginService.writes, 3);
            page.ensureItemVisible(pick);
            verify(pick.mapToItem(scroll, 0, pick.height).y <= scroll.height);
            mouseClick(pick);
            const picker = PopoutService.colorPickerModal;
            verify(picker.opened);
            compare(picker.pickerTitle, "状态栏歌词颜色");
            compare(picker.selectedColor, preview.color);
            dialog.close();
            tryVerify(() => !dialog.item);
            wait(0);
            // The color dialog must merge a concurrent edit after the popout closes.
            main.expanded = true;
            try {
                const mainSlider = findChild(main, "lyricSize");
                tryVerify(() => mainSlider.visible && mainSlider.mapToItem(main, 0, mainSlider.height).y <= main.height);
                mainSlider.forceActiveFocus();
                keyClick(Qt.Key_End);
                compare(PluginService.saved.barLyricStyle.size, 32);
            } finally {
                main.expanded = false;
            }
            picker.choose(Qt.color("#0099ee"));
            compare(PluginService.saved.barLyricStyle, {size: 32, family: font, color: "#0099ee"});
            compare(horizontalLabel.sungColor, Qt.color("#0099ee"));
            compare(verticalLabel.sungColor, horizontalLabel.sungColor);
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const reopened = control(dialogContents(dialog).page, "barLyricStyle");
            reopened.toggle();
            const restore = findChild(reopened, "resetLyricStyle");
            tryVerify(() => restore.visible && restore.mapToItem(reopened, 0, restore.height).y <= reopened.height);
            compare(findChild(reopened, "lyricSize").value, 32);
            compare(findChild(reopened, "lyricFamily").currentValue, font);
            compare(findChild(reopened, "lyricColor").text, "#0099ee");
            compare(PluginService.writes, 5);
            mouseClick(restore);
            compare(PluginService.saved.barLyricStyle, {});
            compare(main.preview.overrides, {});
            checkBarStyle({size: widget.textSize, family: originalFont, color: Theme.widgetTextColor.toString()});
            compare(PluginService.saved.currentLyricStyle, popupStyle);
            compare(PluginService.writes, 6);
        }

        function test_barLyricStyleLayout() {
            const thickness = widget.widgetThickness;
            try {
                widget.widgetThickness = 24;
                PluginService.saved = {barLyricStyle: {size: 32}, showIcon: false, showVisualizer: true,
                                       visualizerPosition: "background", maxTextWidth: 96};
                LyricsService.controller = {synced: false, plainLines: ["长句测试".repeat(10)]};
                verify(waitForPolish(popup.Window.window));
                compare(horizontalLabel.lineCount, 1);
                compare(horizontalLabel.width, 96);
                verify(horizontalLabel.truncated && horizontalLabel.paintedHeight <= widget.widgetThickness);
                verify(verticalLabel.lineCount <= 2 && verticalLabel.truncated);
                verify(verticalLabel.paintedWidth <= widget.widgetThickness);
                compare(horizontalWaveform.width, horizontalLabel.paintedWidth);
                compare(verticalWaveform.height, verticalLabel.height);
                LyricsService.controller = {synced: false, plainLines: ["短句"]};
                verify(waitForPolish(popup.Window.window));
                verify(!horizontalLabel.truncated);
                verify(Math.abs(horizontal.implicitWidth - horizontalLabel.paintedWidth) <= 1);
                compare(horizontalWaveform.width, horizontal.implicitWidth);
                widget.widgetThickness = 52;
                verify(waitForPolish(popup.Window.window));
                compare(horizontalLabel.fontInfo.pixelSize, 32);
                compare(verticalLabel.font.pixelSize, 32);
                verify(horizontalLabel.paintedWidth > 52);
                widget.widgetThickness = 24;
                verify(waitForPolish(popup.Window.window));
                verify(Math.abs(horizontal.implicitWidth - horizontalLabel.paintedWidth) <= 1);
                PluginService.savePluginData(widget.pluginId, "barLyricStyle", {size: 22});
                verify(waitForPolish(popup.Window.window));
                verify(Math.abs(horizontal.implicitWidth - horizontalLabel.paintedWidth) <= 1);
                PluginService.saved = {showIcon: false};
                LyricsService.controller = {synced: false, plainLines: ["状态栏字体预览 Aa 123"]};
                verify(waitForPolish(popup.Window.window));
                for (const size of [20, 32, 16, 28]) {
                    PluginService.savePluginData(widget.pluginId, "barLyricStyle", {size});
                    verify(waitForPolish(popup.Window.window));
                    verify(!horizontalLabel.truncated);
                    verify(Math.abs(horizontal.implicitWidth - horizontalLabel.paintedWidth) <= 1,
                        "requested " + size + "px, width " + horizontal.implicitWidth + " vs " + horizontalLabel.paintedWidth);
                }
            } finally {
                widget.widgetThickness = thickness;
            }
        }

        function test_barLyricStyleTranslationAndFallback() {
            const style = {size: 17, family: Qt.fontFamilies()[0], color: "#34cbef"};
            PluginService.saved = {barLyricStyle: style, translateLyrics: true};
            LyricsService.controller = {synced: false, plainLines: ["Example"]};
            expectRequest("Example").finish('[[["翻译示例"]]]');
            tryCompare(horizontalLabel, "text", "翻译示例");
            compare(verticalLabel.text, horizontalLabel.text);
            checkBarStyle(style);
            LyricsService.controller = {pending: true, plainLines: []};
            compare(horizontalLabel.text, "Loading lyrics…");
            checkBarStyle(style);
            LyricsService.controller = {state: "none", plainLines: []};
            compare(verticalLabel.text, player.trackTitle);
            checkBarStyle(style);
            compare(ProcessLog.starts, 1);
        }

        function test_lyricStyleEditor() {
            widget.parentScreen = {height: 900, y: 0};
            PluginService.writes = 0;
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const dialog = PopoutManager.current;
            const page = dialogContents(dialog).page;
            const editor = findChild(page, "lyricStyleEditor");
            const group = findChild(editor, "lyricStates");
            const slider = findChild(editor, "lyricSize");
            const family = findChild(editor, "lyricFamily");
            const color = findChild(editor, "lyricColor");
            const preview = findChild(editor, "lyricPreview");
            const reset = findChild(editor, "resetLyricStyle");
            const picker = PopoutService.colorPickerModal;
            const fullPage = findChild(settings, "lyricStyleEditor");
            const pick = findChild(editor, "pickLyricColor");
            mouseClick(editor, 30, 20);
            verify(waitForPolish(popup.Window.window));
            // Wait for the section's animated clip to reveal its last control.
            tryVerify(() => editor.expanded && pick.visible && pick.height > 0
                && pick.mapToItem(editor, 0, pick.height).y > slider.height + preview.height
                && pick.mapToItem(editor, 0, pick.height).y <= editor.height);
            verify(waitForPolish(popup.Window.window));
            compare(group.currentIndex, 1);
            compare(editor.settingKey, "currentLyricStyle");
            compare(family.transientSurfaceTracker, dialog.transientSurfaceTracker);
            compare(slider.value, Theme.fontSizeLarge);
            compare(family.currentValue, "跟随主题");
            compare(color.text, Theme.primary.toString());
            verify(!reset.enabled);
            compare(PluginService.writes, 0);

            slider.forceActiveFocus();
            keyClick(Qt.Key_Right);
            const size = Theme.fontSizeLarge + 1;
            compare(PluginService.saved.currentLyricStyle.size, size);
            const font = family.options.find(name => Qt.fontFamilies().includes(name) && name !== preview.font.family);
            verify(!!font);
            family.commitOption(font);
            inputColor(color, "#AAbbCC");
            const current = {size, color: "#aabbcc", family: font};
            compare(PluginService.saved.currentLyricStyle, current);
            compare(PluginService.writes, 3);
            checkLineStyle(0, current, true);
            compare(preview.font.pixelSize, size);
            compare(preview.font.family, font);
            compare(preview.color, Qt.color("#aabbcc"));
            compare(fullPage.preview.size, size);
            compare(fullPage.preview.family, font);
            compare(fullPage.preview.color, preview.color);
            inputColor(color, "#BAD");
            compare(color.text, "#aabbcc");
            compare(PluginService.writes, 3);

            group.requestFocus();
            keyClick(Qt.Key_Left);
            compare(editor.settingKey, "playedLyricStyle");
            compare(slider.value, Theme.fontSizeMedium);
            compare(color.text, Theme.surfaceText.toString());
            compare(family.currentValue, "跟随主题");
            compare(PluginService.writes, 3);
            mouseClick(pick);
            verify(picker.opened, "picker " + pick.mapToItem(editor, 0, pick.height).y + " in section " + editor.height);
            compare(picker.selectedColor, Theme.surfaceText);
            group.requestFocus();
            keyClick(Qt.Key_Left);
            compare(editor.settingKey, "upcomingLyricStyle");
            picker.choose(Qt.color("#654321"));
            compare(PluginService.saved.playedLyricStyle, {color: "#654321"});
            compare(PluginService.writes, 4);
            compare(color.text, Theme.surfaceText.toString());
            slider.forceActiveFocus();
            keyClick(Qt.Key_End);
            compare(PluginService.saved.upcomingLyricStyle, {size: 48});
            compare(PluginService.writes, 5);
            group.requestFocus();
            keyClick(Qt.Key_Left);
            compare(slider.value, size);
            compare(family.currentValue, font);
            compare(color.text, "#aabbcc");
            verify(reset.enabled);
            mouseClick(reset);
            compare(PluginService.saved.currentLyricStyle, {});
            compare(fullPage.preview.size, Theme.fontSizeLarge);
            compare(slider.value, Theme.fontSizeLarge);
            compare(family.currentValue, "跟随主题");
            compare(color.text, Theme.primary.toString());
            compare(PluginService.saved.playedLyricStyle, {color: "#654321"});
            compare(PluginService.saved.upcomingLyricStyle, {size: 48});
            rightClickWidget();
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const reopened = findChild(dialogContents(dialog).page, "lyricStyleEditor");
            reopened.toggle();
            tryVerify(() => findChild(reopened, "lyricStates").visible);
            findChild(reopened, "lyricStates").requestFocus();
            keyClick(Qt.Key_Right);
            compare(findChild(reopened, "lyricSize").value, 48);
            compare(PluginService.writes, 6);
        }

        function test_lyricColorAfterDismiss() {
            // Opening a separate picker can dismiss the bar popout.
            widget.parentScreen = {height: 480, y: 0};
            PluginService.saved = {currentLyricStyle: {size: 22}};
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const dialog = PopoutManager.current;
            const {page, scroll} = dialogContents(dialog);
            const editor = findChild(page, "lyricStyleEditor");
            const pick = findChild(editor, "pickLyricColor");
            editor.toggle();
            verify(waitForPolish(popup.Window.window));
            tryVerify(() => pick.visible && pick.mapToItem(scroll, 0, pick.height).y > scroll.height
                && pick.mapToItem(editor, 0, pick.height).y <= editor.height);
            page.ensureItemVisible(pick);
            verify(pick.mapToItem(scroll, 0, pick.height).y <= scroll.height);
            mouseClick(pick);
            const picker = PopoutService.colorPickerModal;
            verify(picker.opened);
            dialog.close();
            tryVerify(() => !dialog.item);
            wait(0); // Process the Loader's deferred deletion of the settings page.
            PluginService.savePluginData(widget.pluginId, "currentLyricStyle", {size: 26});
            picker.choose(Qt.color("#0099ee"));
            compare(PluginService.saved.currentLyricStyle, {size: 26, color: "#0099ee"});
        }

        function test_lyricStyleSwitchWithFocus() {
            const editor = findChild(settings, "lyricStyleEditor");
            const group = findChild(editor, "lyricStates");
            const color = findChild(editor, "lyricColor");
            const family = findChild(editor, "lyricFamily");
            const font = Qt.fontFamilies()[0];
            PluginService.saved = {currentLyricStyle: {family: font}};
            PluginService.writes = 0;
            editor.expanded = true;
            try {
                verify(waitForPolish(popup.Window.window));
                tryVerify(() => color.visible && editor.height > color.mapToItem(editor, 0, color.height).y
                    && color.mapToItem(editor, 0, 0).y > group.height + color.height);
                family.commitOption("跟随主题");
                compare(PluginService.saved.currentLyricStyle, {});
                compare(PluginService.writes, 1);
                mouseClick(color);
                verify(color.inputFocused);
                color.selectAll();
                keyClick(Qt.Key_Backspace);
                color.insertText("#8945ac");
                mouseClick(Array.from(group.children).find(child => child.text === "已播放"));
                compare(editor.settingKey, "playedLyricStyle");
                compare(PluginService.saved.currentLyricStyle, {color: "#8945ac"});
                compare(color.text, Theme.surfaceText.toString());
                compare(PluginService.writes, 2);
            } finally {
                group.selectItem(1);
                editor.expanded = false;
                tryVerify(() => !color.visible);
            }
        }

        function test_rightClickSettings_data() {
            return [{tag: "horizontal", position: 0, height: 1080}, {tag: "vertical", position: 2, height: 480}];
        }

        function rightClickWidget() {
            mouseClick(widget, widget.width / 2, widget.height / 2, Qt.RightButton);
        }

        function test_rightClickSettings(data) {
            PluginService.saved = {lyricAlignment: "right", showIcon: false, maxTextWidth: 410, maxCharacters: 80};
            widget.axis = {isVertical: data.position === 2, edge: data.position === 2 ? "left" : "top"};
            widget.barConfig = {position: data.position};
            widget.parentScreen = {height: data.height, y: 0};
            verify(waitForPolish(popup.Window.window));
            const anchor = widget.pillAnchor();
            mouseClick(widget);
            const lyricsDialog = PopoutManager.current;
            verify(lyricsDialog.shouldBeVisible && widget.interactionActive);
            PluginService.writes = 0;
            rightClickWidget();
            const dialog = PopoutManager.current;
            verify(!!dialog && dialog.shouldBeVisible);
            verify(!lyricsDialog.shouldBeVisible);
            compare(dialog.pluginId, widget.pluginId);
            compare(dialog.trigger.position, data.position);
            compare(dialog.trigger.section, anchor.section);
            compare(dialog.trigger.x, anchor.trigger.x);
            compare(dialog.trigger.y, anchor.trigger.y);
            compare(dialog.trigger.width, anchor.trigger.width);
            compare(dialog.trigger.source, widget);
            verify(waitForPolish(popup.Window.window));
            const {panel, scroll, page} = dialogContents(dialog);
            compare(panel.headerText, "歌词设置");
            verify(!!page && page.compact);
            compare(control(page, "lyricAlignment").currentIndex, 2);
            compare(control(page, "maxTextWidth").value, 410);
            compare(control(page, "maxCharacters").value, 80);
            compare(control(page, "showIcon").value, false);
            compare(PluginService.writes, 0);
            selectChoice(page, "lyricAlignment", "居中");
            compare(control(settings, "lyricAlignment").currentIndex, 1);
            compare(view.itemAtIndex(0).children[0].horizontalAlignment, Text.AlignHCenter);
            mouseClick(control(page, "showIcon"), 12, 12);
            tryCompare(widget, "showIcon", true);
            verify(scroll.clip && scroll.height > 0 && dialog.popupHeight < data.height);
            if (data.height === 480) {
                verify(scroll.contentHeight > scroll.height);
                mouseWheel(scroll, scroll.width / 2, scroll.height - 15, 0, -120);
                tryVerify(() => scroll.contentY > 0);
                mouseWheel(scroll, scroll.width / 2, scroll.height - 15, 0, -2400);
                tryVerify(() => scroll.atYEnd);
                const last = control(page, "maxTextWidth");
                verify(last.mapToItem(scroll, 0, 0).y >= 0);
                verify(last.mapToItem(scroll, 0, last.height).y <= scroll.height + 1);
            }
            mouseClick(panel.children[0].children[1].item);
            tryCompare(dialog, "shouldBeVisible", false);
            rightClickWidget();
            verify(dialog.shouldBeVisible);
            verify(waitForPolish(popup.Window.window));
            compare(control(dialogContents(dialog).page, "lyricAlignment").currentIndex, 1);
            rightClickWidget();
            verify(!dialog.shouldBeVisible);
            mouseClick(widget);
            verify(lyricsDialog.shouldBeVisible);
            mouseClick(widget);
            verify(!lyricsDialog.shouldBeVisible);
            compare(PluginService.saved.lyricAlignment, "center");
            compare(PluginService.writes, 2);
            compare(ProcessLog.starts, 0);
        }

        function test_settingsKeyboardAndDismiss() {
            widget.parentScreen = {height: 720, y: 0};
            LyricsService.controller = {synced: false, plainLines: ["Test"]};
            PluginService.saved = {translateLyrics: "false"};
            PluginService.writes = 0;
            widget.toggleWithMode("settings");
            const dialog = PopoutManager.current;
            verify(waitForPolish(popup.Window.window));
            const page = dialogContents(dialog).page;
            const group = control(page, "lyricAlignment");
            compare(group.currentIndex, 0);
            compare(control(page, "translateLyrics").value, false);
            compare(PluginService.writes, 0);
            group.requestFocus();
            keyClick(Qt.Key_Right);
            tryCompare(group, "currentIndex", 1);
            compare(widget.lyricAlignment, Text.AlignHCenter);
            compare(PluginService.writes, 1);
            keyClick(Qt.Key_Escape);
            tryCompare(dialog, "shouldBeVisible", false);
            rightClickWidget();
            verify(dialog.shouldBeVisible);
            dialog.backgroundClicked();
            verify(!dialog.shouldBeVisible);
            rightClickWidget();
            mouseClick(widget);
            verify(widget.interactionActive && !dialog.shouldBeVisible);
            widget.toggleWithMode("all");
            verify(!widget.interactionActive);
            compare(PluginService.saved.translateLyrics, "false");
            compare(ProcessLog.starts, 0);
        }

        readonly property var barAnimations: ["roll", "rollDown", "slide", "slideRight", "fade", "zoom"]
        readonly property var barEffects: [...barAnimations, "random", "none"]

        function test_barMotionSettings() {
            widget.parentScreen = {height: 900, y: 0};
            PluginService.saved = {barLyricEffect: "invalid"};
            PluginService.writes = 0;
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const page = dialogContents(PopoutManager.current).page;
            const group = control(page, "barLyricEffect");
            const toggle = control(page, "scrollLongLyrics");
            compare(group.currentIndex, 0);
            compare(widget.barLyricEffect, "roll");
            verify(widget.scrollLongLyrics && toggle.value);
            compare(PluginService.writes, 0);
            const labels = ["上滚", "下滚", "左滑", "右滑", "淡入", "缩放", "随机", "关闭"];
            for (const [i, effect] of barEffects.entries()) {
                if (i > 0)
                    selectChoice(page, "barLyricEffect", labels[i]);
                compare(control(settings, "barLyricEffect").currentIndex, i);
                compare(widget.barLyricEffect, effect);
            }
            selectChoice(settings, "barLyricEffect", "随机");
            compare(group.model[group.currentIndex].value, "random");
            page.ensureItemVisible(toggle);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "scrollLongLyrics", false);
            verify(!control(settings, "scrollLongLyrics").value);
            rightClickWidget();
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const reopened = dialogContents(PopoutManager.current).page;
            compare(control(reopened, "barLyricEffect").currentIndex, barEffects.indexOf("random"));
            compare(control(reopened, "scrollLongLyrics").value, false);
            compare(PluginService.writes, barEffects.length + 1);
            selectChoice(reopened, "barLyricEffect", "上滚");
            compare(widget.barLyricEffect, "roll");
        }

        function test_barEffectLabels() {
            const group = control(settings, "barLyricEffect");
            const width = settings.width;
            const size = Theme.fontSizeMedium;
            try {
                Theme.fontSizeMedium = 21;
                for (const available of [320, 364, 420]) {
                    settings.width = available;
                    verify(waitForPolish(popup.Window.window));
                    const buttons = Array.from(group.children).filter(child => !!child.text);
                    compare(buttons.length, barEffects.length);
                    for (const button of buttons)
                        verify(button.contentNaturalWidth <= button.width, button.text);
                }
            } finally {
                settings.width = width;
                Theme.fontSizeMedium = size;
            }
        }

        function test_barTransition_data() {
            return barEffects.map(effect => ({tag: effect, effect}));
        }

        function test_barTransition(data) {
            PluginService.saved = {barLyricEffect: data.effect, showVisualizer: true, visualizerPosition: "right"};
            const next = "这是竖栏需要换行的第二句";
            const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 30, x: next}]);
            const startWidth = horizontalViewport.width;
            const startHeight = verticalViewport.height;
            player.position = controller.lines[1].t;
            compare(horizontalLabel.text, next);
            compare(verticalLabel.text, horizontalLabel.text);
            if (data.effect !== "none") {
                const effect = widget.transitionEffect;
                if (data.effect !== "random")
                    compare(effect, data.effect);
                tryVerify(() => [horizontalBlock, verticalBlock].every(block => block.progress > 0 && block.progress < 1), 200);
                compare(widget.transitionEffect, effect);
                verify(horizontalViewport.width > startWidth && horizontalViewport.width < horizontalLabel.width);
                verify(verticalViewport.height > startHeight && verticalViewport.height < verticalLabel.height);
                for (const clip of [horizontalViewport, verticalViewport]) {
                    const incoming = clip.children[0];
                    const outgoing = clip.children[1];
                    verify(clip.clip && outgoing.visible);
                    compare(outgoing.text, "开头");
                    verify(!outgoing.children[0].sweeping);
                    compare(outgoing.children[0].color, Theme.primary);
                    if (effect === "roll") {
                        verify(incoming.y > 0 && outgoing.y < 0);
                        fuzzyCompare(outgoing.y + outgoing.height, incoming.y, 0.01);
                    } else if (effect === "rollDown") {
                        verify(incoming.y < 0 && outgoing.y > 0);
                        fuzzyCompare(incoming.y + incoming.height, outgoing.y, 0.01);
                        fuzzyCompare(outgoing.y, incoming.height * clip.parent.progress, 0.01);
                    } else if (effect === "slide") {
                        verify(incoming.x > 0 && outgoing.x < 0);
                        fuzzyCompare(outgoing.x + outgoing.width, incoming.x, 0.01);
                    } else if (effect === "slideRight") {
                        verify(incoming.x < 0 && outgoing.x > 0);
                        fuzzyCompare(incoming.x + incoming.width, outgoing.x, 0.01);
                        fuzzyCompare(outgoing.x, incoming.width * clip.parent.progress, 0.01);
                    } else if (effect === "fade") {
                        verify(incoming.opacity < 1 && outgoing.opacity < 1);
                        compare(incoming.scale, 1);
                    } else {
                        compare(effect, "zoom");
                        verify(incoming.scale < 1 && outgoing.scale > 1);
                    }
                }
                verify(horizontalWaveform.x > horizontalViewport.width);
                tryVerify(() => horizontalBlock.progress === 1 && verticalBlock.progress === 1);
                compare(widget.transitionEffect, effect);
            }
            for (const clip of [horizontalViewport, verticalViewport]) {
                compare(clip.parent.progress, 1);
                compare(clip.children[0].x, 0);
                compare(clip.children[0].y, 0);
                compare(clip.children[0].opacity, 1);
                compare(clip.children[0].scale, 1);
                verify(!clip.children[1].visible);
                compare(clip.children[1].text, "");
            }
            compare(horizontalViewport.width, horizontalLabel.width);
            compare(verticalViewport.height, verticalLabel.height);
        }

        function test_randomBarTransitions() {
            PluginService.saved = {barLyricEffect: "random"};
            PluginService.writes = 0;
            const controller = loadTimedLyrics(Array.from({length: 12}, (_, i) => ({t: i * 10, x: "换句 " + i})));
            let last = "";
            for (const index of [1, 2, 3, 4]) {
                // DMS resamples the player's position when playback resumes.
                verify(controller.seekToLine(index));
                const effect = widget.transitionEffect;
                verify(horizontalBlock.progress < 1 && verticalBlock.progress < 1);
                verify(barAnimations.includes(effect) && effect !== last);
                player.isPlaying = false;
                compare(horizontalBlock.progress, 1);
                compare(verticalBlock.progress, 1);
                player.isPlaying = true;
                last = effect;
            }
            player.position = controller.lines[8].t;
            compare(horizontalBlock.progress, 1);
            Theme.reduceMotion = true;
            player.position = controller.lines[9].t;
            compare(verticalBlock.progress, 1);
            compare(widget.transitionEffect, last);
            Theme.reduceMotion = false;
            player.position = controller.lines[10].t;
            verify(widget.transitionEffect !== last && horizontalBlock.progress < 1);
            player.position = controller.lines[11].t;
            compare(horizontalBlock.progress, 1);
            compare(verticalBlock.progress, 1);
            compare(PluginService.saved.barLyricEffect, "random");
            compare(PluginService.writes, 0);
        }

        function test_barTransitionInterrupted() {
            const controller = loadTimedLyrics(Array.from({length: 10}, (_, i) => ({t: i * 10, x: "换句 " + i})));
            player.position = controller.lines[1].t;
            verify(horizontalBlock.progress < 1);
            player.position = controller.lines[2].t;
            compare(horizontalLabel.text, "换句 2");
            compare(horizontalBlock.progress, 1);
            player.position = controller.lines[3].t;
            verify(horizontalBlock.progress < 1);
            PluginService.saved = {barLyricEffect: "slide"};
            compare(horizontalBlock.progress, 1);
            player.position = controller.lines[4].t;
            verify(horizontalBlock.progress < 1);
            Theme.reduceMotion = true;
            compare(horizontalBlock.progress, 1);
            player.position = controller.lines[5].t;
            compare(horizontalBlock.progress, 1);
            Theme.reduceMotion = false;
            player.position = controller.lines[9].t;
            compare(horizontalBlock.progress, 1);
            LyricsService.controller = {pending: true, plainLines: []};
            compare(horizontalLabel.text, "Loading lyrics…");
            compare(horizontalBlock.progress, 1);
        }

        function test_scrollLongLyrics() {
            PluginService.saved = {karaoke: false, maxTextWidth: 80, showVisualizer: true, visualizerPosition: "background"};
            const text = "这是一句较长的歌词";
            const controller = loadTimedLyrics([{t: 0, x: text}, {t: 5, x: text}, {t: 10, x: "短句"}]);
            const frame = horizontalViewport.children[0];
            verify(frame.overflow > 0 && !horizontalLabel.truncated);
            compare(horizontalViewport.width, 80);
            compare(frame.offset, 0);
            tryVerify(() => frame.offset > 1);
            player.isPlaying = false;
            const paused = frame.offset;
            wait(120);
            compare(frame.offset, paused);
            player.isPlaying = true;
            tryCompare(frame, "offset", frame.overflow);
            compare(horizontalWaveform.width, 80);
            compare(verticalLabel.x, 0);
            player.position = controller.lines[1].t;
            tryCompare(frame, "offset", 0);
            compare(horizontalBlock.progress, 1);
            Theme.reduceMotion = true;
            verify(horizontalLabel.truncated && frame.overflow === 0);
            Theme.reduceMotion = false;
            PluginService.savePluginData(widget.pluginId, "scrollLongLyrics", false);
            verify(horizontalLabel.truncated && frame.overflow === 0);
            player.position = controller.lines[2].t;
            compare(horizontalLabel.text, "短句");
            verify(!horizontalLabel.truncated);
            compare(frame.offset, 0);
        }

        function test_visualizerInheritedPreference() {
            // An upgraded configuration can have a DMS preference and no plugin-specific key.
            PluginService.saved = {showIcon: false};
            PluginService.writes = 0;
            SettingsData.audioVisualizerEnabled = true;
            tryCompare(AudioService, "monitors", 1);
            const mainToggle = control(settings, "showVisualizer");
            compare(mainToggle.value, true);
            verify(horizontalWaveform.item && verticalWaveform.item);
            widget.parentScreen = {height: 900, y: 0};
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const {page, loader} = dialogContents(PopoutManager.current);
            verify(loader.source.toString().endsWith("LyricsStatusSettings.qml?revision=2"));
            const toggle = control(page, "showVisualizer");
            compare(toggle.value, true);
            compare(PluginService.writes, 0);
            page.ensureItemVisible(toggle);
            mouseClick(toggle, 12, 12);
            tryCompare(AudioService, "monitors", 0);
            compare(PluginService.saved.showVisualizer, false);
            compare(mainToggle.value, false);
            SettingsData.audioVisualizerEnabled = false;
            SettingsData.audioVisualizerEnabled = true;
            verify(!widget.showVisualizer && !toggle.value && !mainToggle.value);
            mouseClick(mainToggle, 12, 12);
            tryCompare(AudioService, "monitors", 1);
            SettingsData.audioVisualizerEnabled = false;
            verify(widget.showVisualizer && toggle.value && mainToggle.value);
            compare(PluginService.saved.showVisualizer, true);
            compare(PluginService.writes, 2);
        }

        function test_visualizerSettings() {
            widget.parentScreen = {height: 900, y: 0};
            PluginService.saved = {showVisualizer: "false", visualizerPosition: "invalid", lyricAlignment: "right"};
            PluginService.writes = 0;
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const dialog = PopoutManager.current;
            const page = dialogContents(dialog).page;
            const toggle = control(page, "showVisualizer");
            const group = control(page, "visualizerPosition");
            compare(toggle.value, false);
            verify(!group.visible && !widget.showVisualizer);
            compare(PluginService.writes, 0);
            page.ensureItemVisible(toggle);
            mouseClick(toggle, 12, 12);
            tryCompare(group, "visible", true);
            verify(waitForPolish(popup.Window.window));
            compare(group.currentIndex, 0);
            compare(widget.visualizerPosition, "left");
            compare(control(settings, "showVisualizer").value, true);
            page.ensureItemVisible(group);
            selectChoice(page, "visualizerPosition", "右侧");
            compare(control(settings, "visualizerPosition").currentIndex, 1);
            compare(widget.visualizerPosition, "right");
            selectChoice(settings, "visualizerPosition", "背景");
            compare(group.currentIndex, 2);
            compare(PluginService.saved.visualizerPosition, "background");
            compare(widget.lyricAlignment, Text.AlignRight);
            mouseClick(toggle, 12, 12);
            tryCompare(group, "visible", false);
            tryCompare(AudioService, "monitors", 0);
            rightClickWidget();
            mouseClick(control(settings, "showVisualizer"), 12, 12);
            rightClickWidget();
            verify(waitForPolish(popup.Window.window));
            const reopened = control(dialogContents(dialog).page, "visualizerPosition");
            verify(reopened.visible);
            compare(reopened.currentIndex, 2);
            reopened.requestFocus();
            keyClick(Qt.Key_Right);
            tryCompare(widget, "visualizerPosition", "left");
            compare(PluginService.writes, 6);
            compare(ProcessLog.starts, 0);
        }

        function test_visualizerLayout_data() {
            return [{tag: "short", icon: true, text: "测试"}, {tag: "elided", icon: false, text: "长句测试".repeat(12)}];
        }

        function test_visualizerLayout(data) {
            LyricsService.controller = {synced: false, plainLines: [data.text]};
            PluginService.saved = {showIcon: data.icon, maxTextWidth: 96};
            verify(waitForPolish(popup.Window.window));
            const width = horizontal.implicitWidth;
            const height = vertical.implicitHeight;
            const textWidth = horizontalLabel.width;
            const textHeight = verticalLabel.height;
            const popupHeight = popup.height;
            verify(!horizontalWaveform.item && !verticalWaveform.item);
            if (!data.icon)
                compare(textWidth, 96);
            for (const mode of ["left", "right", "background"]) {
                PluginService.saved = {showIcon: data.icon, maxTextWidth: 96, showVisualizer: true, visualizerPosition: mode};
                verify(waitForPolish(popup.Window.window));
                verify(!!horizontalWaveform.item && !!verticalWaveform.item);
                compare(AudioService.monitors, 1);
                compare(horizontalLabel.text, data.text);
                compare(verticalLabel.text, data.text);
                compare(horizontalLabel.width, textWidth);
                compare(verticalLabel.height, textHeight);
                compare(popup.height, popupHeight);
                verify(verticalWaveform.width <= widget.widgetThickness);
                verify(horizontalWaveform.height <= widget.widgetThickness);
                if (mode === "background") {
                    compare(horizontal.implicitWidth, width);
                    compare(vertical.implicitHeight, height);
                    compare(horizontalWaveform.width, textWidth);
                    compare(verticalWaveform.height, textHeight);
                    for (const loader of [horizontalWaveform, verticalWaveform]) {
                        verify(loader.z < 0);
                        verify(loader.item.opacity > 0 && loader.item.opacity < 0.3);
                    }
                } else {
                    compare(horizontal.implicitWidth, width + horizontalWaveform.width + Theme.spacingXS);
                    compare(vertical.implicitHeight, height + verticalWaveform.height + Theme.spacingXXS);
                    if (mode === "left") {
                        verify(horizontalWaveform.x + horizontalWaveform.width < horizontalViewport.x);
                        verify(verticalWaveform.y + verticalWaveform.height < verticalViewport.y);
                    } else {
                        verify(horizontalWaveform.x > textWidth);
                        verify(verticalWaveform.y > textHeight);
                    }
                }
            }
            PluginService.saved = {showIcon: data.icon, maxTextWidth: 96, showVisualizer: false};
            verify(waitForPolish(popup.Window.window));
            compare(horizontal.implicitWidth, width);
            compare(vertical.implicitHeight, height);
            verify(!horizontalWaveform.item && !verticalWaveform.item);
        }

        function test_visualizerPillActions_data() {
            return [
                {tag: "horizontal-left", vertical: false, mode: "left"},
                {tag: "horizontal-right", vertical: false, mode: "right"},
                {tag: "horizontal-background", vertical: false, mode: "background"},
                {tag: "vertical-top", vertical: true, mode: "left"},
                {tag: "vertical-bottom", vertical: true, mode: "right"},
                {tag: "vertical-background", vertical: true, mode: "background"}
            ];
        }

        function test_visualizerPillActions(data) {
            widget.axis = {isVertical: data.vertical, edge: data.vertical ? "left" : "top"};
            widget.barConfig = {position: data.vertical ? 2 : 0};
            widget.parentScreen = {height: 900, y: 0};
            PluginService.saved = {showIcon: false, showVisualizer: true, visualizerPosition: data.mode};
            verify(waitForPolish(popup.Window.window));
            const pill = Array.from(widget.children).find(child => child.visible && child.contentItem && child.isVerticalOrientation !== undefined);
            const waveform = pill.contentItem.children[0].children[1].children[1].item;
            verify(!!waveform && waveform.visible);
            const center = waveform.mapToItem(widget, waveform.width / 2, waveform.height / 2);
            verify(center.x > 0 && center.x < widget.width && center.y > 0 && center.y < widget.height);
            mouseClick(waveform);
            verify(widget.interactionActive);
            mouseClick(waveform, waveform.width / 2, waveform.height / 2, Qt.RightButton);
            verify(!widget.interactionActive);
            verify(waitForPolish(popup.Window.window));
            const page = dialogContents(PopoutManager.current).page;
            compare(control(page, "showVisualizer").value, true);
            compare(control(page, "visualizerPosition").currentIndex, ["left", "right", "background"].indexOf(data.mode));
            compare(player.position, 0);
            compare(AudioService.monitors, 1);
        }

        function waveformBars(waveform) {
            return Array.from(waveform.children).filter(item => item.index !== undefined);
        }

        function test_visualizerWaveform() {
            Theme.reduceMotion = true;
            LyricsService.controller = {synced: false, plainLines: ["波形测试".repeat(10)]};
            PluginService.saved = {showVisualizer: true};
            verify(waitForPolish(popup.Window.window));
            const waveform = horizontalWaveform.item;
            const width = horizontal.implicitWidth;
            const side = waveformBars(waveform);
            compare(side.length, 6);
            verify(side.every(bar => bar.height === 2));
            // A transient shorter than the sample interval should still appear once.
            music.level = 1.5;
            music.level = 0.25;
            tryVerify(() => side[5].height > waveform.height * 0.4);
            const hit = side[5].height;
            tryCompare(side[4], "height", hit);
            const afterHit = side[5].height;
            verify(afterHit < hit / 2);
            compare(horizontal.implicitWidth, width);
            PluginService.saved = {showVisualizer: true, visualizerPosition: "background"};
            verify(waitForPolish(popup.Window.window));
            const background = waveformBars(waveform);
            verify(background.length > 6 && background.length <= 48);
            compare(background[0].height, 0);
            compare(background[background.length - 1].height, afterHit);
            AudioService.sink = headphones;
            compare(findChild(widget, "peakMonitor").node, music);
            compare(background[background.length - 1].height, afterHit);
            Pipewire.links.values = [link(music, headphones)];
            compare(background[background.length - 1].height, afterHit);
            Theme.reduceMotion = false;
            music.level = 1;
            tryVerify(() => background[background.length - 1].height > waveform.height * 0.4);
            music.level = 0;
            tryCompare(background[background.length - 1], "height", 0);
        }

        function test_visualizerSourceIsolation() {
            Pipewire.links.values = [link(music, AudioService.output), link(browser, AudioService.output)];
            secondPlayer.isPlaying = true;
            PluginService.saved = {showVisualizer: true, visualizerPosition: "background"};
            const monitor = findChild(widget, "peakMonitor");
            compare(monitor.node, music);
            browser.level = 1;
            AudioService.output.level = 1;
            monitor.sample();
            compare(monitor.inputLevel, 0);
            compare(monitor.samples.length, 0);

            mouseClick(openChoices(sourceButton, 2).itemAtIndex(1));
            compare(deviceButton.current, AudioService.output);
            compare(monitor.node, browser);
            monitor.sample();
            verify(monitor.samples[0] > 0);
            mouseClick(openChoices(sourceButton, 2).itemAtIndex(0));
            compare(monitor.node, music);
            compare(monitor.samples.length, 0);
            music.level = 0.25;
            compare(monitor.inputLevel, 0.25);
            browser.level = 0;
            AudioService.output.level = 0.6;
            compare(monitor.inputLevel, 0.25);
            Pipewire.nodes.values = [browser, AudioService.output];
            compare(monitor.node, null);
            compare(AudioService.monitors, 0);
            compare(Proc.moves.length, 0);
        }

        function test_visualizerCompressedMusic_data() {
            return [
                {tag: "near-full", base: 0.98, limited: false},
                {tag: "one-channel-limited", base: 0.98, limited: true},
                {tag: "same-peak-each-tick", base: 0.96, limited: false, repeated: true},
                {tag: "above-full", base: 1.01, limited: false}
            ];
        }

        function test_visualizerCompressedMusic(data) {
            Theme.reduceMotion = true;
            PluginService.saved = {showVisualizer: true};
            verify(waitForPolish(popup.Window.window));
            const monitor = findChild(widget, "peakMonitor");
            // Step through exact ticks so the six columns always cover one beat.
            for (let beat = 0; beat < 4; ++beat) {
                for (const rise of [0, 0.005, 0.015, 0.02, 0.015, 0.005]) {
                    if (data.repeated)
                        music.levels = [1, 1];
                    const value = data.base + rise;
                    music.levels = [data.limited ? 1 : value, value];
                    monitor.sample();
                }
            }
            for (const loader of [horizontalWaveform, verticalWaveform]) {
                const heights = waveformBars(loader.item).map(bar => bar.height);
                const high = Math.max(...heights);
                const low = Math.min(...heights);
                verify(high - low >= Math.round(loader.height * 0.3), heights.join(","));
                verify(heights[3] > heights[0] && heights[3] > heights[5]);
                verify(high < loader.height && low >= 2);
            }
        }

        function test_visualizerSteadyAndSilent() {
            Theme.reduceMotion = true;
            PluginService.saved = {showVisualizer: true};
            verify(waitForPolish(popup.Window.window));
            const monitor = findChild(widget, "peakMonitor");
            const bars = waveformBars(horizontalWaveform.item);
            function hold(level) {
                music.level = level;
                for (let i = 0; i <= monitor.capacity; ++i)
                    monitor.sample();
                const height = bars[0].height;
                verify(bars.every(bar => bar.height === height));
                return height;
            }
            const loud = hold(1);
            verify(loud > horizontalWaveform.height * 0.35 && loud < horizontalWaveform.height * 0.75);
            const quiet = hold(0.25);
            verify(quiet > 2 && quiet < loud);
            compare(hold(0), 2);
            compare(monitor.samples.length, 0);
            music.level = 1;
            monitor.sample();
            compare(bars[5].height, loud);
        }

        function test_visualizerSubscription() {
            const width = horizontal.implicitWidth;
            Pipewire.nodes.values = [AudioService.output];
            PluginService.saved = {showVisualizer: true};
            compare(AudioService.monitors, 0);
            verify(!horizontalWaveform.item);
            compare(horizontal.implicitWidth, width);
            Pipewire.nodes.values = [music, AudioService.output];
            tryVerify(() => horizontal.implicitWidth > width);
            compare(AudioService.monitors, 1);
            AudioService.pipewireReady = false;
            tryCompare(AudioService, "monitors", 0);
            AudioService.pipewireReady = true;
            tryCompare(AudioService, "monitors", 1);
            player.isPlaying = false;
            tryCompare(AudioService, "monitors", 0);
            tryCompare(horizontal, "implicitWidth", width);
            player.isPlaying = true;
            tryCompare(AudioService, "monitors", 1);
            widget.axis = {isVertical: true, edge: "left"};
            widget.surfaceContext = {live: false};
            tryCompare(AudioService, "monitors", 0);
            widget.surfaceContext = {live: true};
            tryCompare(AudioService, "monitors", 1);
            widget.visible = false;
            tryCompare(AudioService, "monitors", 0);
            widget.visible = true;
            tryCompare(AudioService, "monitors", 1);
            MprisController.activePlayer = null;
            tryCompare(AudioService, "monitors", 0);
            verify(!horizontalWaveform.item && !verticalWaveform.item);
            MprisController.activePlayer = player;
            tryCompare(AudioService, "monitors", 1);
            PluginService.saved = {showVisualizer: true, showFallbackTitle: false};
            LyricsService.controller = {synced: false, plainLines: []};
            tryCompare(AudioService, "monitors", 0);
            compare(ProcessLog.starts, 0);
        }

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
            tryCompare(widget, "translateLyrics", true);
            const first = expectRequest("Hello world");
            compare(widget.displayText, "Hello world");
            checkPopupLine(view.itemAtIndex(0), "Hello world");
            first.finish('[[["你好，","Hello"],["世界","world"]],null,"en"]');
            compare(widget.displayText, "你好，世界");
            compare(horizontalLabel.text, "你好，世界");
            compare(verticalLabel.text, "你好，世界");
            verify(view.itemAtIndex(0).highlighted);
            checkPopupLine(view.itemAtIndex(0), "你好，世界", "Hello world");
            checkPopupLine(view.itemAtIndex(1), "你好");
            expectRequest("こんにちは").finish('[[["您好"]]]');
            checkPopupLine(view.itemAtIndex(2), "您好", "こんにちは");
            compare(ProcessLog.starts, 2);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "translateLyrics", false);
            compare(widget.displayText, "Hello world");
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
            compare(widget.displayText, "末行");
            checkPopupLine(view.itemAtIndex(2), "末行", "Last");
            expectRequest("First").finish('[[["首行"]]]');
            compare(ProcessLog.starts, 3);
            verify(waitForPolish(popup.Window.window));
            mouseClick(view.itemAtIndex(3).children[1]);
            compare(player.position, 34);
            compare(widget.displayText, "重复");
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
            compare(widget.displayText, "甲和乙加一");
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
            compare(widget.displayText, translated.slice(0, 11) + "…");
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
            PluginService.saved = {translateLyrics: true};
            tryCompare(ProcessLog, "starts", 1);
            compare(widget.displayText, "Original");
            compare(widget.activeTranslation, null);
        }

        function test_translationSourceReplaced() {
            const controller = loadTimedLyrics([{t: 0, x: "Before"}, {t: 6, x: "Skipped"}]);
            PluginService.saved = {translateLyrics: true};
            const previous = expectRequest("Before");
            controller.lines = controller.prepareLines([{t: 0, x: "After"}], {});
            verify(!previous.running);
            previous.finish('[[["过期"]]]');
            expectRequest("After").finish('[[["更新"]]]');
            compare(widget.displayText, "更新");
            checkPopupLine(view.itemAtIndex(0), "更新", "After");
            controller.plainLines = ["Plain"];
            controller.synced = false;
            expectRequest("Plain").finish('[[["纯文本"]]]');
            compare(widget.displayText, "纯文本");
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
            compare(widget.displayText, "Shared");
            next.finish('[[["新译文"]]]');
            compare(widget.displayText, "新译文");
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
            const lines = Array.from({length: data.count}, (_, i) => ({t: i * 3, x: ("测试文本 " + i + " ").repeat(9)}));
            LyricsService.controller = {player, synced: true, lines};
            tryCompare(view, "count", data.count);
            verify(waitForPolish(popup.Window.window));
            if (view.contentHeight > view.height) {
                mouseWheel(view, 10, 20, 0, -240);
                tryVerify(() => view.browsing && !view.moving);
            }
            // Instantiate the wrapped last row before scrolling to its measured bottom.
            view.positionViewAtIndex(data.count - 1, ListView.Visible);
            tryVerify(() => !!view.itemAtIndex(data.count - 1));
            verify(waitForPolish(popup.Window.window));
            view.positionViewAtEnd();
            verify(waitForPolish(popup.Window.window));
            // positionViewAtEnd stops at the last row; the user can also scroll into the trailing margin.
            if (!view.atYEnd) {
                mouseWheel(view, 40, 60, 0, -1200);
                tryVerify(() => view.atYEnd && !view.moving);
            }
            verify(view.clip && view.height > 0 && view.height <= 360);
            const last = view.itemAtIndex(data.count - 1);
            verify(view.atYEnd && !!last, "scroll did not reach the last row");
            verify(last.mapToItem(view, 0, last.height).y <= view.height + 1, "last row clipped");
            compare(cover.height, popup.item.implicitHeight + PopoutMetrics.contentPadding);
            insideCover(column);
            insideCover(view);
            insideCover(albumArt);
            insideCover(trackInfo);
            for (const button of transport.children)
                insideCover(button);
        }

        function test_nowPlayingLayout() {
            compare(titleLabel.text, player.trackTitle);
            compare(artistLabel.text, player.trackArtist);
            verify(titleLabel.font.pixelSize > artistLabel.font.pixelSize);
            verify(titleLabel.font.weight > artistLabel.font.weight);
            compare(transport.children.length, 5);
            verify(buttons[1].width > buttons[0].width);
            compare(buttons[0].width, buttons[2].width);
            const height = popup.height;
            for (const width of [388, 290, 388]) {
                popup.width = width;
                verify(waitForPolish(popup.Window.window));
                verify(trackInfo.x > artworkSlot.x + artworkSlot.width);
                fuzzyCompare(trackInfo.y + trackInfo.height / 2, artworkSlot.y + artworkSlot.height / 2, 1);
                verify(artistLabel.y >= titleLabel.y + titleLabel.height);
                compare(artistLabel.x, titleLabel.x);
                verify(!titleLabel.truncated && !artistLabel.truncated);
                if (width === 388) {
                    verify(transport.x > trackInfo.x + trackInfo.width);
                    fuzzyCompare(transport.y + transport.height / 2, artworkSlot.y + artworkSlot.height / 2, 1);
                    compare(popup.height, height);
                } else {
                    verify(transport.y > Math.max(artworkSlot.y + artworkSlot.height, trackInfo.y + trackInfo.height));
                    fuzzyCompare(transport.x + transport.width / 2, header.width / 2, 1);
                }
                for (const button of transport.children) {
                    fuzzyCompare(button.y + button.height / 2, transport.height / 2, 1);
                    insideCover(button);
                }
                verify(view.y > header.y + header.height);
            }
        }

        function test_longTrackLabels() {
            const height = popup.height;
            const position = buttons[1].mapToItem(popup, 0, 0);
            player.trackTitle = "很长的歌名".repeat(5) + "\n现场版";
            player.trackArtist = "LongArtistName".repeat(5);
            verify(waitForPolish(popup.Window.window));
            compare(titleLabel.text, player.trackTitle.replace("\n", " "));
            compare(artistLabel.text, player.trackArtist);
            compare(popup.height, height);
            compare(buttons[1].mapToItem(popup, 0, 0), position);
            for (const label of [titleLabel, artistLabel]) {
                compare(label.lineCount, 1);
                verify(label.truncated);
                verify(label.mapToItem(header, label.width, 0).x < transport.x);
                const tooltip = label.children[1];
                mouseMove(label, 5, 5);
                tryCompare(tooltip, "shown", true);
                compare(tooltip.text, label.text);
                mouseMove(albumArt, 5, 5);
                tryCompare(tooltip, "shown", false);
            }
        }

        function test_missingTrackLabels() {
            const height = popup.height;
            player.trackArtist = "  ";
            verify(waitForPolish(popup.Window.window));
            compare(titleLabel.text, player.trackTitle);
            verify(!artistLabel.visible);
            fuzzyCompare(trackInfo.y + titleLabel.height / 2, artworkSlot.height / 2, 1);
            player.trackTitle = "";
            player.trackArtist = "  只有歌手  ";
            verify(waitForPolish(popup.Window.window));
            compare(titleLabel.text, "只有歌手");
            verify(!artistLabel.visible);
            compare(popup.height, height);
            player.trackArtist = "";
            verify(waitForPolish(popup.Window.window));
            verify(!titleLabel.visible && !artistLabel.visible);
            compare(popup.height, height);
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
            player.position = 10;
            loadTimedLyrics([{t: 0, x: "第一行"}, {t: 10, x: "第二行\n翻译"}]);
            compare(widget.displayText, "第二行 / 翻译");
            LyricsService.controller = {synced: false, plainLines: ["", "  非同步歌词  "]};
            compare(widget.displayText, "非同步歌词");
            LyricsService.controller = {state: "none", synced: false, plainLines: []};
            compare(widget.displayText, player.trackTitle);
            PluginService.saved = {showFallbackTitle: false};
            verify(!widget.shouldDisplay);
        }

        function test_error() {
            LyricsService.controller = {state: "error", synced: false, plainLines: []};
            tryCompare(view, "count", 0);
            verify(waitForPolish(popup.Window.window));
            verify(emptyLabel.visible);
            compare(emptyLabel.text, "Lyrics provider unavailable");
            insideCover(emptyLabel);
        }

        function art(color) {
            const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="' + color + '"/></svg>';
            return "data:image/svg+xml," + encodeURIComponent(svg);
        }

        function test_backdropInset() {
            widget.parentScreen = {height: 900, y: 0};
            TrackArtService.resolvedArtUrl = art("blue");
            mouseClick(widget);
            const dialog = PopoutManager.current;
            try {
                const surface = dialog.item.children[0].children[0].item;
                const background = surface.children[0];
                tryCompare(background, "visible", true);
                verify(waitForPolish(popup.Window.window));
                const gap = PopoutMetrics.contentPadding / 2;
                const pos = background.mapToItem(dialog.item, 0, 0);
                compare(pos.x, gap);
                compare(pos.y, gap);
                compare(dialog.popupWidth - pos.x - background.width, gap);
                compare(dialog.popupHeight - pos.y - background.height, gap);
                compare(background.radius, Theme.windowRadius - gap);
                compare(surface.children[1].mapToItem(background, 0, 0), Qt.point(Theme.spacingM, Theme.spacingM));
            } finally {
                dialog.close();
            }
        }

        function test_cover() {
            const height = popup.height;
            compare(albumArt.width, albumArt.height);
            compare(albumArt.cornerRadius, albumArt.width / 2);
            verify(albumArt.showPlaceholder);
            compare(albumArt.rotation, 0);
            TrackArtService.resolvedArtUrl = art("red");
            tryCompare(cover, "visible", true);
            tryCompare(albumArt, "hasRenderedImage", true);
            compare(albumArt.artUrl, cover.artUrl);
            TrackArtService.ready = false;
            tryCompare(cover, "visible", false);
            tryCompare(albumArt, "showPlaceholder", true);
            compare(popup.height, height);
            TrackArtService.resolvedArtUrl = art("blue");
            TrackArtService.ready = true;
            tryCompare(cover, "artUrl", art("blue"));
            tryCompare(cover, "visible", true);
            TrackArtService.resolvedArtUrl = "";
            tryCompare(cover, "visible", false);
            tryCompare(albumArt, "showPlaceholder", true);
            compare(albumArt.rotation, 0);
            compare(popup.height, height);
            verify(column.visible && view.height > 0);
        }

        function test_rotatingCover() {
            player.isPlaying = false;
            TrackArtService.resolvedArtUrl = art("green");
            tryCompare(albumArt, "hasRenderedImage", true);
            wait(100);
            compare(albumArt.rotation, 0);
            mouseClick(buttons[1]);
            tryVerify(() => albumArt.rotation > 4);
            mouseClick(buttons[1]);
            const paused = albumArt.rotation;
            wait(120);
            compare(albumArt.rotation, paused);
            mouseClick(buttons[1]);
            verify(albumArt.rotation >= paused);
            tryVerify(() => albumArt.rotation > paused + 1);
            popup.item.parentPopout = {shouldBeVisible: false};
            try {
                const hidden = albumArt.rotation;
                wait(120);
                compare(albumArt.rotation, hidden);
            } finally {
                popup.item.parentPopout = null;
            }
            tryVerify(() => albumArt.rotation > paused + 3);
            Theme.reduceMotion = true;
            wait(100);
            compare(albumArt.rotation, 0);
            Theme.reduceMotion = false;
            tryVerify(() => albumArt.rotation > 1);
            TrackArtService.resolvedArtUrl = "";
            tryCompare(albumArt, "showPlaceholder", true);
            compare(albumArt.rotation, 0);
        }

        function test_coverWhileSwitchingPlayers() {
            TrackArtService.resolvedArtUrl = art("green");
            tryCompare(cover, "visible", true);
            MprisController.activePlayer = null;
            tryCompare(cover, "visible", false);
            compare(cover.artUrl, "");
            compare(albumArt.artUrl, "");
            tryCompare(albumArt, "showPlaceholder", true);
            TrackArtService.resolvedArtUrl = art("blue");
            MprisController.activePlayer = secondPlayer;
            tryCompare(cover, "visible", true);
            compare(cover.artUrl, art("blue"));
            tryCompare(albumArt, "hasRenderedImage", true);
            compare(albumArt.artUrl, cover.artUrl);
            compare(albumArt.rotation, 0);
        }

        function openChoices(button, count) {
            mouseClick(button);
            verify(waitForPolish(popup.Window.window));
            verify(button.expanded);
            const list = findChild(popup.item, "playbackChoices");
            verify(!!list && list.visible);
            tryCompare(list, "count", count);
            insideCover(list);
            return list;
        }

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
            PluginService.saved = {onlyWhenPlaying: true};
            verify(!widget.shouldDisplay);
            compare(LyricsService.refs, 0);
            mouseClick(buttons[1]);
            verify(widget.shouldDisplay);
            compare(LyricsService.refs, 1);
        }

        function test_iconToggle() {
            const toggle = control(settings, "showIcon");
            tryCompare(toggle, "isInitialized", true);
            const widthOn = horizontal.implicitWidth;
            const heightOn = vertical.implicitHeight;
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "showIcon", false);
            tryVerify(() => horizontal.implicitWidth < widthOn && vertical.implicitHeight < heightOn);
            compare(vertical.implicitWidth, verticalLabel.implicitWidth);
            mouseClick(toggle, 12, 12);
            tryCompare(widget, "showIcon", true);
            tryCompare(horizontal, "implicitWidth", widthOn);
            tryCompare(vertical, "implicitHeight", heightOn);
        }
    }
}
