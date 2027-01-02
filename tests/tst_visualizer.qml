import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Common
import qs.Services

WidgetTest {
    name: "Visualizer"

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
        verify(!widget.bar.showVisualizer && !toggle.value && !mainToggle.value);
        mouseClick(mainToggle, 12, 12);
        tryCompare(AudioService, "monitors", 1);
        SettingsData.audioVisualizerEnabled = false;
        verify(widget.bar.showVisualizer && toggle.value && mainToggle.value);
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
        verify(!group.visible && !widget.bar.showVisualizer);
        compare(PluginService.writes, 0);
        page.ensureItemVisible(toggle);
        mouseClick(toggle, 12, 12);
        tryCompare(group, "visible", true);
        verify(waitForPolish(popup.Window.window));
        compare(group.currentIndex, 0);
        compare(widget.bar.visualizerPosition, "left");
        compare(control(settings, "showVisualizer").value, true);
        page.ensureItemVisible(group);
        selectChoice(page, "visualizerPosition", "右侧");
        compare(control(settings, "visualizerPosition").currentIndex, 1);
        compare(widget.bar.visualizerPosition, "right");
        selectChoice(settings, "visualizerPosition", "背景");
        compare(group.currentIndex, 2);
        compare(PluginService.saved.visualizerPosition, "background");
        compare(widget.session.lyricAlignment, Text.AlignRight);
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
        tryCompare(widget.bar, "visualizerPosition", "left");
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
}
