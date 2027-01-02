import QtQuick
import qs.Services

WidgetTest {
    name: "Clock"

    function test_externalSeekAtTrackStart() {
        const controller = loadTimedLyrics(Array.from({length: 60}, (_, i) => ({t: 3 * i, x: "测试行 " + i})));
        // On a track switch within one player, DMS distrusts large initial positions.
        controller.positionTrusted = false;
        player.position = 0.4;
        tryVerify(firstAtTop);
        player.position = 63.5;
        tryCompare(widget.session, "activeLine", 21, 500);
        tryVerify(() => centered(21));
        compare(horizontalLabel.text, "测试行 21");
        compare(verticalLabel.text, "测试行 21");
        compare(player.position, 63.5);
        compare(player.playCalls, 0);
        verify(!controller.positionTrusted);
        player.position = 9.5;
        tryCompare(widget.session, "activeLine", 3, 500);
        controller.positionTrusted = true;
        controller.reanchor();
        controller.activeIndex = 7;
        compare(widget.session.activeLine, 3);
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
        compare(widget.session.activeLine, 1);
        player.dbusName = "org.mpris.MediaPlayer2.fixture";
        DMSService.isConnected = true;
        positionRead()({result: {value: 38000000}});
        compare(widget.session.activeLine, 1);
        compare(player.position, 38);
        verify(!controller.positionTrusted);
    }

    function test_externalSeekWithoutNotification() {
        loadEmbeddedLyrics("[00:00]开头\n[00:30]中间\n[01:00]最后");
        player.position = 1;
        player.dbusName = "org.mpris.MediaPlayer2.fixture";
        DMSService.isConnected = true;
        positionRead()({result: {value: 64000000}});
        compare(widget.session.activeLine, 0);
        positionRead()({result: {value: 64250000}});
        compare(widget.bar.displayText, "最后");
        compare(player.position, 1);
        fuzzyCompare(seekbar.value, 64.25 / 180, 0.001);
        for (let i = 0; i < 60; i++)
            MprisController.refreshPosition(player);
        compare(DMSService.reads.length, 0);
        compare(player.playCalls, 0);
        const delayed = positionRead();
        compare(widget.session.activeLine, 2);
        player.position = 31;
        delayed({result: {value: 64500000}});
        compare(widget.session.activeLine, 1);
        fuzzyCompare(seekbar.value, 31 / 180, 0.001);
        const paused = positionRead();
        player.isPlaying = false;
        paused({result: {value: 65000000}});
        verify(findChild(widget, "lyricPositionCheck").running);
        compare(DMSService.reads.length, 0);
        compare(widget.session.activeLine, 1);
        compare(player.playCalls, 0);
    }

    function test_externalSeekProviderWithoutNotification() {
        const controller = loadTimedLyrics([{t: 0, x: "首句"}, {t: 40, x: "末句"}]);
        player.dbusName = "org.mpris.MediaPlayer2.fixture";
        DMSService.isConnected = true;
        verify(controller.positionTrusted);
        positionRead()({result: {value: 47500000}});
        compare(widget.session.activeLine, 0);
        positionRead()({result: {value: 47800000}});
        compare(widget.bar.displayText, "末句");
        compare(controller.activeIndex, 0);
        compare(player.position, 0);
        player.position = 14;
        tryCompare(widget.session, "activeLine", 0);
        positionRead()({result: {value: 14100000}});
        positionRead()({result: {value: 120850000}});
        compare(widget.session.activeLine, 1);
        fuzzyCompare(seekbar.value * 180, 120.85, 0.01);
        controller.activeIndex = 0;
        controller.positionTrusted = false;
        controller.reanchor();
        compare(widget.session.activeLine, 1);
        positionRead()({result: {value: 13850000}});
        compare(widget.session.activeLine, 0);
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
        compare(widget.session.activeLine, 0);
        const delayed = positionRead();
        player.trackChanged();
        controller.plainLines = ["[00:00]新开头", "[00:10]新末行"];
        delayed({result: {value: 65250000}});
        compare(widget.bar.displayText, "新开头");
        positionRead()({result: {value: 65500000}});
        compare(widget.bar.displayText, "新开头");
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
        compare(widget.bar.displayText, "纯文本");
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
        compare(widget.session.activeLine, 0);
        fuzzyCompare(seekbar.value * 180, 30.778, 0.01);
        compare(player.position, 42);
        compare(player.playCalls, 0);
    }

    function test_externalSeekSubsecond() {
        loadEmbeddedLyrics("[00:00]开头\n[00:30.90]中间\n[02:00]最后");
        player.position = 31.15;
        player.dbusName = "org.mpris.MediaPlayer2.fixture";
        DMSService.isConnected = true;
        compare(widget.session.activeLine, 1);
        positionRead()({result: {value: 30500000}});
        compare(widget.session.activeLine, 0);
        fuzzyCompare(seekbar.value * 180, 30.5, 0.01);
        positionRead()({result: {value: 30920000}});
        compare(widget.session.activeLine, 1);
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
        compare(widget.session.activeLine, 1);
        compare(seekbar.value, 35 / 180);
        mousePress(progress, progress.width / 2, 2);
        positionRead()({result: {value: 19000000}});
        compare(widget.session.activeLine, 0);
        compare(seekbar.value, 0.5);
        compare(player.position, 120);
        const delayed = positionRead();
        mouseRelease(progress, progress.width / 2, 2);
        delayed({result: {value: 19000000}});
        compare(widget.session.activeLine, 2);
        compare(player.position, 90);
        // A fresh remote position takes precedence over the released drag preview.
        positionRead()({result: {value: 22000000}});
        compare(widget.session.activeLine, 0);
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
            compare(widget.session.activeLine, 1);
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
        compare(widget.session.activeLine, 1);
        fuzzyCompare(seekbar.value * 180, 136.622, 0.01);
        const old = positionRead();
        DMSService.isConnected = false;
        old({result: {value: 4000000}});
        compare(widget.session.activeLine, 1);
        verify(!findChild(widget, "lyricPositionCheck").running);
        compare(player.position, 45);
    }

    function test_clockRateAndPause() {
        const controller = loadTimedLyrics([{t: 0, x: "开头"}, {t: 42.6, x: "第二句"}, {t: 43.4, x: "第三句"}]);
        player.position = 42;
        player.rate = 2;
        tryCompare(widget.session, "activeLine", 1, 450);
        player.isPlaying = false;
        const paused = seekbar.value;
        wait(200);
        compare(seekbar.value, paused);
        compare(widget.session.activeLine, 1);
        controller.activeIndex = 0;
        player.isPlaying = true;
        tryCompare(widget.session, "activeLine", 2, 550);
        compare(player.position, 42);
    }
}
