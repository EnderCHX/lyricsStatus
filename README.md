# Lyrics Status

一个适用于 DMS 2.1.2 及更高版本的状态栏插件。它读取当前 MPRIS 播放器，并复用 DMS 内置的 `LyricsService`、缓存和歌词提供器，在状态栏显示正在唱的歌词行。

## 安装

在项目根目录执行以下命令，只复制插件文件和说明文档。

```sh
install -Dm644 -t ~/.config/dms/plugins/lyricsStatus \
    plugin.json LyricsStatus.qml LyricsStatusSettings.qml README.md
```

首次安装后重启 DMS，在 **Settings → Bar → Add Widget** 中添加 **Lyrics Status**。

更新已启用的插件时，复制文件后运行以下命令。状态返回 `loaded` 表示已加载。

```sh
dms ipc call plugins reload lyricsStatus
dms ipc call plugins status lyricsStatus
```

如果没有歌词，请在 DMS 的媒体设置中打开歌词功能，并启用至少一个歌词提供器。插件不直接向第三方歌词网站发送请求，歌曲信息由 DMS 内置服务按照其当前配置处理。

## 设置

- **显示歌词图标** 控制左侧图标。
- **仅在播放时显示** 让暂停状态下的插件隐藏。
- **加载时显示提示** 在歌词请求期间显示加载文本。
- **找不到歌词时显示歌曲名** 没有歌词时显示当前歌曲标题。
- **最大字符数** 控制状态栏文本的字符数。
- **最大显示宽度** 限制状态栏文本占用的像素宽度。

## 歌词弹窗

点击状态栏插件可查看歌词列表。弹窗使用当前歌曲的专辑封面作为背景，没有可用封面时保留默认背景。

右上角的三个按钮依次控制**上一首**、**播放或暂停**、**下一首**。中间的图标随播放状态切换，播放器不支持的操作会自动禁用。

## 说明

歌词显示依赖播放客户端提供的 MPRIS 元数据和 DMS 已启用的歌词提供器。某些播放器只提供歌曲标题而不提供艺术家，歌词服务可能因此无法匹配。
