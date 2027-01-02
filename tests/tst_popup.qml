import QtQuick
import qs.Common
import qs.Services

WidgetTest {
    name: "Popup"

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
        compare(widget.session.lyricLine, "短行");
        verify(view.itemAtIndex(0).mapToItem(view, 0, 0).y >= 0);
        insideCover(view);
    }

    function test_lyricsAndFallback() {
        player.position = 10;
        loadTimedLyrics([{t: 0, x: "第一行"}, {t: 10, x: "第二行\n翻译"}]);
        compare(widget.bar.displayText, "第二行 / 翻译");
        LyricsService.controller = {synced: false, plainLines: ["", "  非同步歌词  "]};
        compare(widget.bar.displayText, "非同步歌词");
        LyricsService.controller = {state: "none", synced: false, plainLines: []};
        compare(widget.bar.displayText, player.trackTitle);
        PluginService.saved = {showFallbackTitle: false};
        verify(!widget.bar.shouldDisplay);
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
}
