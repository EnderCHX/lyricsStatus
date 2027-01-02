import QtQuick
import qs.Common
import qs.Services

WidgetTest {
    name: "BarMotion"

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
        compare(widget.bar.effect, "roll");
        verify(widget.bar.scrollLongLyrics && toggle.value);
        compare(PluginService.writes, 0);
        const labels = ["上滚", "下滚", "左滑", "右滑", "淡入", "缩放", "随机", "关闭"];
        for (const [i, effect] of barEffects.entries()) {
            if (i > 0)
                selectChoice(page, "barLyricEffect", labels[i]);
            compare(control(settings, "barLyricEffect").currentIndex, i);
            compare(widget.bar.effect, effect);
        }
        selectChoice(settings, "barLyricEffect", "随机");
        compare(group.model[group.currentIndex].value, "random");
        page.ensureItemVisible(toggle);
        mouseClick(toggle, 12, 12);
        tryCompare(widget.bar, "scrollLongLyrics", false);
        verify(!control(settings, "scrollLongLyrics").value);
        rightClickWidget();
        rightClickWidget();
        verify(waitForPolish(popup.Window.window));
        const reopened = dialogContents(PopoutManager.current).page;
        compare(control(reopened, "barLyricEffect").currentIndex, barEffects.indexOf("random"));
        compare(control(reopened, "scrollLongLyrics").value, false);
        compare(PluginService.writes, barEffects.length + 1);
        selectChoice(reopened, "barLyricEffect", "上滚");
        compare(widget.bar.effect, "roll");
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
            const effect = widget.bar.transitionEffect;
            if (data.effect !== "random")
                compare(effect, data.effect);
            tryVerify(() => [horizontalBlock, verticalBlock].every(block => block.progress > 0 && block.progress < 1), 200);
            compare(widget.bar.transitionEffect, effect);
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
            compare(widget.bar.transitionEffect, effect);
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
            const effect = widget.bar.transitionEffect;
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
        compare(widget.bar.transitionEffect, last);
        Theme.reduceMotion = false;
        player.position = controller.lines[10].t;
        verify(widget.bar.transitionEffect !== last && horizontalBlock.progress < 1);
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
}
