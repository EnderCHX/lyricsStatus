import QtQuick
import QtTest
import qs.Services
import qs.DCommon.Common

// Exercise the two public entry points the way DMS loads them. No WidgetTest
// instance should preload their imports or keep a subscription alive here.
TestCase {
    id: suite
    name: "Loading"
    visible: true
    when: windowShown
    width: 900
    height: 950

    function initTestCase() {
        Style.settings = {reduceMotion: true};
        MprisController.player.isPlaying = false;
        MprisController.player.position = 3;
        LyricsService.controller = {player: MprisController.player, synced: false,
                                    plainLines: ["[00:01]甲", "[00:05]乙"]};
    }

    function init() {
        failOnWarning(/.*/);
        PluginService.writes = 0;
    }

    function load(file, revised) {
        const path = Qt.resolvedUrl("../" + file).toString();
        const url = revised ? PluginService.pluginComponentUrl("lyricsStatus", path) : path;
        const component = Qt.createComponent(url, Component.PreferSynchronous, suite);
        compare(component.status, Component.Ready, component.errorString());
        const item = createTemporaryObject(component, suite);
        verify(!!item, component.errorString());
        item.pluginService = PluginService;
        compare(item.pluginId, "lyricsStatus");
        return item;
    }

    function test_independentSettings() {
        PluginService.saved = {barLyricStyle: {size: 23}, karaoke: false};
        const page = load("LyricsStatusSettings.qml", true);
        page.width = 420;
        compare(findChild(page, "barLyricStyleEditor").preview.size, 23);
        compare(Array.from(page.content).find(c => c.settingKey === "karaoke").value, false);
        compare(LyricsService.refs, 0);
        compare(PluginService.writes, 0);
    }

    function test_widgetReload() {
        PluginService.saved = {};
        for (const revised of [false, true]) {
            const widget = load("LyricsStatus.qml", revised);
            compare(LyricsService.refs, 1);
            compare(widget.bar.displayText, "甲");
            const horizontal = createTemporaryObject(widget.horizontalBarPill, widget);
            const vertical = createTemporaryObject(widget.verticalBarPill, widget);
            const popup = createTemporaryObject(widget.popoutContent, widget, {width: 388});
            verify(horizontal && vertical && popup);
            compare(popup.session, widget.session);
            compare(popup.audio, widget.audio);
            compare(widget.session.highlight.progress, 0.5);
            tryCompare(MprisController, "positionConsumers", 1);
            widget.destroy();
            tryCompare(LyricsService, "refs", 0);
            tryCompare(MprisController, "positionConsumers", 0);
        }
        compare(PluginService.writes, 0);
    }
}
