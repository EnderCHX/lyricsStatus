pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Services

PluginSettings {
    id: root
    pluginId: "lyricsStatus"
    property bool compact: false
    property var transientSurfaceTracker: null
    // The standalone settings page previews the primary bar. A right click
    // supplies the actual widget's size, including per-bar scaling.
    property int defaultBarTextSize: {
        const config = SettingsData.getPrimaryBarConfig();
        const thickness = Theme.barThickness(config?.innerPadding ?? SettingsData.barInnerPaddingDefault, 1);
        return Theme.barTextSize(thickness, config?.fontScale, config?.maximizeWidgetText);
    }

    // ToggleSetting coerces non-empty strings (including "false") to true.
    function loadValue(key, fallback) {
        // saveValue also needs this default so switching an inherited true to false is saved.
        if (key === "showVisualizer")
            fallback = SettingsData.audioVisualizerEnabled === true;
        if (key === "scrollLongLyrics" || key === "karaoke")
            fallback = true;
        const value = pluginService?.loadPluginData(pluginId, key, fallback) ?? fallback;
        return key === "translateLyrics" || key === "showVisualizer" || key === "scrollLongLyrics" || key === "karaoke"
            ? value === true : value;
    }

    // DMS controls also call saveValue when loading values from the other view.
    function saveValue(key, value) {
        if (!hasPermission || !pluginService?.savePluginData || loadValue(key, undefined) === value)
            return;
        pluginService.savePluginData(pluginId, key, value);
        settingChanged();
    }

    StyledText {
        visible: !root.compact
        text: "Lyrics Status"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        visible: !root.compact
        width: parent.width
        text: "显示当前播放歌曲正在唱的歌词行。歌词由 DMS 内置 LyricsService 和已启用的歌词提供器提供。"
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    StyledText {
        id: alignmentLabel
        text: "弹窗歌词对齐方式"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    component ChoiceSetting: DButtonGroup {
        required property string settingKey
        width: parent.width
        fillWidth: true
        checkEnabled: false
        Accessible.role: Accessible.Grouping

        function loadValue() {
            const value = root.loadValue(settingKey, model[0].value);
            currentIndex = Math.max(0, model.findIndex(option => option.value === value));
        }

        Component.onCompleted: loadValue()
        onSelectionChanged: (index, selected) => {
            if (selected && index !== currentIndex)
                root.saveValue(settingKey, model[index].value);
        }
    }

    ChoiceSetting {
        settingKey: "lyricAlignment"
        Accessible.name: alignmentLabel.text
        model: [
            {text: "左对齐", icon: "format_align_left", value: "left"},
            {text: "居中", icon: "format_align_center", value: "center"},
            {text: "右对齐", icon: "format_align_right", value: "right"}
        ]
    }

    component LyricStyleEditor: DCollapsibleSection {
        id: editor
        required property bool bar
        width: parent.width
        title: bar ? "状态栏歌词样式" : "弹窗歌词样式"
        description: bar ? "横栏和竖栏共用此样式。字号过大时会自动缩小以适应栏宽或栏高。" : ""
        showBackground: true

        readonly property string settingKey: bar ? "barLyricStyle" : statesGroup.model[statesGroup.currentIndex].key
        readonly property string targetName: bar ? "状态栏" : statesGroup.model[statesGroup.currentIndex].text
        // The settings host loads this page independently of the bar widget.
        readonly property QtObject preview: QtObject {
            property var overrides: ({})
            readonly property bool current: editor.settingKey === "currentLyricStyle"
            readonly property int minimumSize: editor.bar ? 8 : 10
            readonly property int maximumSize: editor.bar ? 32 : 48
            readonly property int defaultSize: editor.bar ? root.defaultBarTextSize : current ? Theme.fontSizeLarge : Theme.fontSizeMedium
            readonly property color defaultColor: editor.bar ? Theme.widgetTextColor : current ? Theme.primary : Theme.surfaceText
            readonly property int size: Number.isInteger(overrides?.size) && overrides.size >= minimumSize && overrides.size <= maximumSize
                ? overrides.size : defaultSize
            readonly property color color: validColor(overrides?.color) ? overrides.color : defaultColor
            readonly property string family: typeof overrides?.family === "string" && Qt.fontFamilies().includes(overrides.family)
                ? overrides.family : ""
            readonly property int weight: editor.bar ? Font.Medium : current ? Font.DemiBold : Font.Normal

            function validColor(value) {
                return typeof value === "string" && /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(value);
            }
        }

        // PluginSettings calls loadValue on direct children when either settings view changes.
        function loadValue() {
            preview.overrides = root.loadValue(settingKey, {});
        }

        // The color picker can outlive the popout. Capture the service and the
        // selected state, but merge with the latest values from either view.
        readonly property var saveField: {
            const service = root.hasPermission ? root.pluginService : null;
            const plugin = root.pluginId;
            const key = settingKey;
            return (field, value) => {
                if (!service?.savePluginData)
                    return;
                const saved = service.loadPluginData(plugin, key, {});
                const style = saved && typeof saved === "object" && !Array.isArray(saved) ? saved : {};
                if (style[field] === value || (!style[field] && value === ""))
                    return;
                const updated = Object.assign({}, style);
                if (value === "")
                    delete updated[field];
                else
                    updated[field] = value;
                service.savePluginData(plugin, key, updated);
                root?.settingChanged();
            };
        }

        Component.onCompleted: loadValue()

        DButtonGroup {
            id: statesGroup
            objectName: "lyricStates"
            visible: !editor.bar
            Layout.fillWidth: true
            fillWidth: true
            checkEnabled: false
            Accessible.role: Accessible.Grouping
            Accessible.name: "歌词播放状态"
            currentIndex: 1
            model: [
                {text: "已播放", key: "playedLyricStyle"},
                {text: "正在播放", key: "currentLyricStyle"},
                {text: "未播放", key: "upcomingLyricStyle"}
            ]
            onSelectionChanged: (index, selected) => {
                if (selected && index !== currentIndex) {
                    currentIndex = index;
                    editor.loadValue();
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingS

            StyledText {
                objectName: "lyricPreview"
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                Layout.minimumWidth: 0
                text: "歌词预览 Aa"
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                font.family: editor.preview.family || resolvedFontFamily
                font.pixelSize: editor.preview.size
                font.weight: editor.preview.weight
                color: editor.preview.color
            }

            DActionButton {
                objectName: "resetLyricStyle"
                iconName: "restart_alt"
                tooltipText: "恢复" + editor.targetName + "歌词的默认样式"
                enabled: Object.keys(editor.preview.overrides ?? {}).length > 0
                onClicked: root.saveValue(editor.settingKey, {})
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingM

            StyledText {
                text: "字号"
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.surfaceText
            }

            DSlider {
                objectName: "lyricSize"
                Layout.fillWidth: true
                Accessible.name: editor.targetName + "歌词字号"
                minimum: editor.preview.minimumSize
                maximum: editor.preview.maximumSize
                unit: " px"
                alwaysShowValue: true
                upDownKeysStep: false
                wheelEnabled: false
                Binding on value { value: editor.preview.size }
                onSliderValueChanged: newValue => editor.saveField("size", newValue)
            }
        }

        DDropdown {
            id: familyPicker
            objectName: "lyricFamily"
            Layout.fillWidth: true
            text: "字体"
            readonly property string themeLabel: "跟随主题"
            options: editor.expanded ? [themeLabel].concat(DCommon.Fonts.selectableFamilies("")) : []
            enableFuzzySearch: true
            clampMenuWidth: true
            dropdownWidth: Math.max(1, width - 56)
            transientSurfaceTracker: root.transientSurfaceTracker
            Binding on currentValue { value: editor.preview.family || familyPicker.themeLabel }
            onValueChanged: value => editor.saveField("family", value === themeLabel ? "" : value)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingM

            StyledText {
                text: "颜色"
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.surfaceText
            }

            DTextField {
                objectName: "lyricColor"
                Layout.fillWidth: true
                Accessible.name: editor.targetName + "歌词颜色"
                placeholderText: "#RRGGBB"
                maximumLength: 9
                text: editor.preview.color.toString()
                isError: !editor.preview.validColor(text)
                onEditingFinished: {
                    if (!isError && text.toLowerCase() !== editor.preview.color.toString())
                        editor.saveField("color", text.toLowerCase());
                    text = Qt.binding(() => editor.preview.color.toString());
                }
            }

            DActionButton {
                objectName: "pickLyricColor"
                iconName: "colorize"
                tooltipText: "选择" + editor.targetName + "歌词颜色"
                backgroundColor: editor.preview.color
                iconColor: 0.299 * backgroundColor.r + 0.587 * backgroundColor.g + 0.114 * backgroundColor.b > 0.5 ? "black" : "white"
                enabled: !!PopoutService.colorPickerModal
                onClicked: {
                    const save = editor.saveField;
                    const picker = PopoutService.colorPickerModal;
                    picker.selectedColor = editor.preview.color;
                    picker.pickerTitle = editor.targetName + "歌词颜色";
                    picker.onColorSelectedCallback = color => save("color", color.toString());
                    picker.show(true);
                }
            }
        }
    }

    LyricStyleEditor {
        objectName: "lyricStyleEditor"
        bar: false
    }

    LyricStyleEditor {
        objectName: "barLyricStyleEditor"
        bar: true
    }

    ToggleSetting {
        settingKey: "karaoke"
        label: "歌词逐字高亮"
        description: "状态栏和弹窗中的当前句随播放进度从左向右高亮。优先使用逐字或逐词时间，只有逐句时间时按整句时长估算。"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showIcon"
        label: "显示歌词图标"
        description: "在歌词文本左侧显示图标"
        defaultValue: true
    }

    StyledText {
        id: effectLabel
        text: "状态栏换句效果"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    ChoiceSetting {
        settingKey: "barLyricEffect"
        Accessible.name: effectLabel.text
        // Keep the two-character labels inside their buttons at large theme font scales.
        textSize: {
            const buttonWidth = (width - spacing * (model.length - 1)) / model.length;
            return Math.max(10, Math.min(Theme.fontSizeMedium, Math.floor(buttonWidth / 2 - Theme.spacingXS)));
        }
        model: [
            {text: "上滚", value: "roll"},
            {text: "下滚", value: "rollDown"},
            {text: "左滑", value: "slide"},
            {text: "右滑", value: "slideRight"},
            {text: "淡入", value: "fade"},
            {text: "缩放", value: "zoom"},
            {text: "随机", value: "random"},
            {text: "关闭", value: "none"}
        ]
    }

    ToggleSetting {
        settingKey: "scrollLongLyrics"
        label: "长歌词自动横滚"
        description: "横栏放不下整句时，向左滚动到句尾。关闭后用省略号显示。"
        defaultValue: true
    }

    ToggleSetting {
        id: visualizerToggle
        settingKey: "showVisualizer"
        label: "状态栏音乐可视化"
        description: "只显示当前收听来源的波形。竖栏中，左侧和右侧分别对应歌词上方和下方。"
        defaultValue: SettingsData.audioVisualizerEnabled === true
        onDefaultValueChanged: if (isInitialized) loadValue()
    }

    StyledText {
        id: positionLabel
        visible: visualizerToggle.value
        text: "可视化位置"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    ChoiceSetting {
        settingKey: "visualizerPosition"
        visible: visualizerToggle.value
        Accessible.name: positionLabel.text
        model: [
            {text: "左侧", icon: "align_horizontal_left", value: "left"},
            {text: "右侧", icon: "align_horizontal_right", value: "right"},
            {text: "背景", icon: "layers", value: "background"}
        ]
    }

    ToggleSetting {
        settingKey: "onlyWhenPlaying"
        label: "仅在播放时显示"
        description: "暂停歌曲时隐藏状态栏插件"
        defaultValue: false
    }

    ToggleSetting {
        settingKey: "showLoading"
        label: "加载时显示提示"
        description: "查找歌词时显示 Loading lyrics…"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showFallbackTitle"
        label: "找不到歌词时显示歌曲名"
        description: "没有歌词时保留歌曲标题，方便确认插件正在工作"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "translateLyrics"
        label: "将外文歌词翻译成中文"
        description: "开启后会通过 curl 将含外文的歌词逐行发送给 Google 翻译。有译文时，状态栏只显示译文，弹窗同时显示原文。"
        defaultValue: false
    }

    SliderSetting {
        settingKey: "maxCharacters"
        label: "最大字符数"
        description: "超过此长度的歌词会在状态栏中省略"
        defaultValue: 64
        minimum: 12
        maximum: 160
        unit: " 字"
    }

    SliderSetting {
        settingKey: "maxTextWidth"
        label: "最大显示宽度"
        description: "限制歌词占用的状态栏宽度"
        defaultValue: 320
        minimum: 80
        maximum: 640
        unit: " px"
    }

    StyledText {
        visible: !root.compact
        width: parent.width
        text: "安装后请在 DMS 设置的 Bar 页面中添加 Lyrics Status。若始终显示歌曲名，请先在媒体设置中启用歌词和至少一个歌词提供器。"
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }
}
