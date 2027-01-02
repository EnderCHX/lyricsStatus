pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Services
import qs.Modules.Plugins
import qs.DCommon.Widgets
import "qml/audio"
import "qml/bar"
import "qml/lyrics"
import "qml/popup"
import "qml/settings"

PluginComponent {
    id: root
    pluginId: "lyricsStatus"

    readonly property var activePlayer: MprisController.activePlayer
    readonly property LyricSession session: LyricSession {
        activePlayer: root.activePlayer
        lyrics: LyricsService.controller
        settings: root.pluginData
    }
    readonly property BarState bar: BarState {
        session: root.session
        settings: root.pluginData
        surfaceLive: root.surfaceLive
        widgetThickness: root.widgetThickness
        effectiveIconSize: root.iconSize
        textSize: root.textSize
    }
    readonly property PlayerAudio audio: PlayerAudio {
        activePlayer: root.activePlayer
        visualize: root.bar.showVisualizer && root.bar.shouldDisplay && root.session.playing
            && root.surfaceLive && root.visible && !!root.Window.window?.visible
    }

    horizontalBarPill: Component {
        Item {
            implicitWidth: root.bar.shouldDisplay ? contentRow.implicitWidth : 0
            implicitHeight: contentRow.implicitHeight

            Row {
                id: contentRow
                spacing: Theme.spacingXS
                anchors.verticalCenter: parent.verticalCenter

                DIcon {
                    name: "lyrics"
                    size: root.iconSize
                    color: Theme.widgetTextColor
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.bar.showIcon
                }

                BarLyric {
                    bar: root.bar
                    monitor: root.audio.monitor
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    verticalBarPill: Component {
        Item {
            implicitWidth: root.bar.showIcon ? Math.max(root.iconSize, verticalText.implicitWidth) : verticalText.implicitWidth
            implicitHeight: root.bar.shouldDisplay ? iconColumn.implicitHeight : 0

            Column {
                id: iconColumn
                spacing: Theme.spacingXXS
                anchors.horizontalCenter: parent.horizontalCenter

                DIcon {
                    name: "lyrics"
                    size: root.iconSize
                    color: Theme.widgetTextColor
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.bar.showIcon
                }

                BarLyric {
                    id: verticalText
                    bar: root.bar
                    monitor: root.audio.monitor
                    stacked: true
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }

    popoutWidth: 420
    popoutContent: Component {
        LyricsPopup {
            session: root.session
            audio: root.audio
        }
    }

    pillRightClickAction: () => root.toggleWithMode("settings")

    function toggleWithMode(mode) {
        if (mode !== "settings") {
            root.triggerPopout();
            return;
        }
        root.surfaceContext?.ensureVisible(root);
        const anchor = root.pillAnchor();
        if (!anchor)
            return;
        settingsPopout.setTriggerPosition(anchor.trigger.x, anchor.trigger.y, anchor.trigger.width,
            anchor.section, anchor.screen, anchor.position, anchor.thickness, anchor.spacing, anchor.config, root);
        PopoutManager.requestPopout(settingsPopout, undefined, root.popoutTriggerId);
    }

    SettingsPopout {
        id: settingsPopout
        pluginId: root.pluginId
        pluginService: root.pluginService
        settingsUrl: Qt.resolvedUrl("LyricsStatusSettings.qml")
        contentWidth: root.popoutWidth
        barTextSize: root.textSize
    }
}
