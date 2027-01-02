import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

WidgetTest {
    name: "BarStyle"

    function checkBarStyle(style) {
        for (const label of [horizontalLabel, verticalLabel]) {
            compare(label.font.pixelSize, style.size);
            compare(label.font.family, style.family);
            compare(label.font.weight, Font.Medium);
            compare(label.normalColor, Qt.color(style.color));
            if (label.sweeping)
                compare(label.sungColor, widget.bar.style.customColor ? label.normalColor : Theme.primary);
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
}
