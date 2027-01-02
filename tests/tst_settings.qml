import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

WidgetTest {
    name: "Settings"

    function test_rightClickSettings_data() {
        return [{tag: "horizontal", position: 0, height: 1080}, {tag: "vertical", position: 2, height: 480}];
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
        tryCompare(widget.bar, "showIcon", true);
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
        compare(widget.session.lyricAlignment, Text.AlignHCenter);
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

    function test_iconToggle() {
        const toggle = control(settings, "showIcon");
        tryCompare(toggle, "isInitialized", true);
        const widthOn = horizontal.implicitWidth;
        const heightOn = vertical.implicitHeight;
        mouseClick(toggle, 12, 12);
        tryCompare(widget.bar, "showIcon", false);
        tryVerify(() => horizontal.implicitWidth < widthOn && vertical.implicitHeight < heightOn);
        compare(vertical.implicitWidth, verticalLabel.implicitWidth);
        mouseClick(toggle, 12, 12);
        tryCompare(widget.bar, "showIcon", true);
        tryCompare(horizontal, "implicitWidth", widthOn);
        tryCompare(vertical, "implicitHeight", heightOn);
    }
}
