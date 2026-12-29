import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "lyricsStatus"

    StyledText {
        text: "Lyrics Status"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "显示当前播放歌曲正在唱的歌词行。歌词由 DMS 内置 LyricsService 和已启用的歌词提供器提供。"
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    ToggleSetting {
        settingKey: "showIcon"
        label: "显示歌词图标"
        description: "在歌词文本左侧显示图标"
        defaultValue: true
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
        width: parent.width
        text: "安装后请在 DMS 设置的 Bar 页面中添加 Lyrics Status。若始终显示歌曲名，请先在媒体设置中启用歌词和至少一个歌词提供器。"
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }
}
