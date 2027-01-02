pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Modules.Plugins
import qs.DCommon.Widgets

PluginPopout {
    id: settingsPopout

    required property var pluginService
    required property int barTextSize
    required property url settingsUrl
    pluginContent: Component {
        PopoutComponent {
            headerText: "歌词设置"
            spacing: Theme.spacingS
            headerActions: Component {
                DActionButton {
                    iconName: "close"
                    tooltipText: "关闭设置"
                    Accessible.name: tooltipText
                    buttonSize: 36
                    onClicked: settingsPopout.close()
                }
            }

            DFlickable {
                id: settingsView
                x: Theme.spacingS
                width: parent.width - 2 * Theme.spacingS
                height: Math.min(contentHeight, 520, (settingsPopout.screen?.height ?? 800) * 0.65)
                contentWidth: width
                contentHeight: settings.implicitHeight
                clip: true

                Loader {
                    id: settings
                    width: settingsView.width - Theme.spacingS
                    // Use the same revision as DMS's settings page after a plugin reload.
                    source: {
                        const url = settingsPopout.settingsUrl.toString();
                        return settingsPopout.pluginService?.pluginComponentUrl?.(settingsPopout.pluginId, url) ?? url;
                    }
                    onLoaded: attachSettings(item)
                    function attachSettings(page) {
                        page.compact = true;
                        page.defaultBarTextSize = Qt.binding(() => settingsPopout.barTextSize);
                        page.transientSurfaceTracker = settingsPopout.transientSurfaceTracker;
                        // Let the sliders finish initializing before they can write settings.
                        page.pluginService = Qt.binding(() => settingsPopout.pluginService);
                    }
                }
            }
        }
    }
}
