pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Services
import "../lyrics"

DCollapsibleSection {
    id: editor
    required property PluginSettings page
    required property int barTextSize
    required property var transientSurfaceTracker
    required property bool bar
    width: parent.width
    title: bar ? "状态栏歌词样式" : "弹窗歌词样式"
    description: bar ? "横栏和竖栏共用此样式。字号过大时会自动缩小以适应栏宽或栏高。" : ""
    showBackground: true

    readonly property string settingKey: bar ? "barLyricStyle" : statesGroup.model[statesGroup.currentIndex].key
    readonly property string targetName: bar ? "状态栏" : statesGroup.model[statesGroup.currentIndex].text
    readonly property LyricStyle preview: LyricStyle {
        bar: editor.bar
        barTextSize: editor.barTextSize
        current: editor.settingKey === "currentLyricStyle"
    }

    // PluginSettings calls loadValue on direct children when either settings view changes.
    function loadValue() {
        preview.overrides = editor.page.loadValue(settingKey, {});
    }

    // The color picker can outlive the popout. Capture the service and the
    // selected state, but merge with the latest values from either view.
    readonly property var saveField: {
        const owner = editor.page;
        const service = owner.hasPermission ? owner.pluginService : null;
        const plugin = owner.pluginId;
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
            owner?.settingChanged();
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
            onClicked: editor.page.saveValue(editor.settingKey, {})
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
        transientSurfaceTracker: editor.transientSurfaceTracker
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
