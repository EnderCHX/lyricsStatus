import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

WidgetTest {
    name: "LyricsStyle"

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
}
