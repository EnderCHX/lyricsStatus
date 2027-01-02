#!/usr/bin/env bash
# Run ./tests/run.sh [suite] with DMS running. Set QT_BIN_DIR if Qt 6 tools are elsewhere.
set -euo pipefail
shopt -s globstar

cd "$(dirname "$0")/.."
qt=${QT_BIN_DIR:-/usr/lib/qt6/bin}
dms=""
for modules in "${XDG_RUNTIME_DIR:?}"/quickshell/vfs/*; do
    if [[ -f "$modules/qs/Widgets/MediaArtBackdrop.qml" && -f "$modules/qs/Modules/Plugins/PopoutComponent.qml" ]]; then
        dms="$modules/qs"
        break
    fi
done
[[ -n "$dms" ]] || { echo '请先启动 DMS。' >&2; exit 1; }
"$qt/qmllint" -W 0 -I "$modules" -I /usr/share/dux-qt-runtime/qml LyricsStatus.qml LyricsStatusSettings.qml qml/**/*.{qml,js}

# Use DMS's controls and layout, but isolate settings, playback and translation requests.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
./install.sh "$work"
input="$work/tests"
mkdir "$input"
cp tests/WidgetTest.qml tests/tst_*.qml "$input"
if [[ $# -gt 0 ]]; then
    input="$input/tst_$1.qml"
    [[ -f "$input" ]] || { echo "未找到测试组：$1" >&2; exit 1; }
fi
fixtures="$PWD/tests/fixtures"
cd "$work"

qml_module() {
    local name=$1 dir=${1//.//} source type
    shift
    mkdir -p "$dir"
    echo "module $name" > "$dir/qmldir"
    for source in "$@"; do
        type=$(basename "$source" .qml)
        ln -s "$source" "$dir/$type.qml"
        if grep -q '^pragma Singleton' "$source"; then
            printf 'singleton ' >> "$dir/qmldir"
        fi
        echo "$type 1.0 $type.qml" >> "$dir/qmldir"
    done
}

singleton() {
    printf 'pragma Singleton\nimport QtQuick\nQtObject { %s }\n' "$2" > "$1.qml"
}

printf 'import QtQuick\nQtObject { default property list<QtObject> data }\n' > Singleton.qml
singleton Quickshell 'readonly property var screens: []'
printf 'import QtQuick\nRectangle { clip: true }\n' > ClippingRectangle.qml
qml_module Quickshell "$work"/{Singleton,Quickshell}.qml "$fixtures/ScriptModel.qml"
qml_module Quickshell.Widgets "$work/ClippingRectangle.qml"
qml_module Quickshell.Io "$fixtures"/{Process,ProcessLog,StdioCollector}.qml
singleton MprisPlaybackState 'enum State { Stopped, Playing, Paused }'
qml_module Quickshell.Services.Mpris "$fixtures/MprisPlayer.qml" "$work/MprisPlaybackState.qml"
singleton PwLinkState 'enum State { Error, Unlinked, Init, Negotiating, Allocating, Paused, Active }'
printf 'import QtQuick\nQtObject { property var objects: [] }\n' > PwObjectTracker.qml
qml_module Quickshell.Services.Pipewire "$fixtures"/{Pipewire,PwNodePeakMonitor}.qml "$work"/{PwLinkState,PwObjectTracker}.qml
# Exercise the installed LyricsController and bar mouse handlers without a backend.
singleton MediaOptions 'property var enabledLyricsProviders: []; property bool waveProgress: false'
singleton PopoutMetrics 'readonly property int contentPadding: 16'
singleton Log 'function scoped(name) { return console; }'
singleton LayerShell 'function envUsesOverlay(name, fallback) { return false; }'
singleton BlurService 'readonly property bool enabled: false'
singleton BarWidgetService 'function registrationForItem(item) { return null; }'
singleton CompositorService 'function getScreenScale(screen) { return 1; } function framePeerSurfacesUseOverlayForScreen(screen) { return false; }'
qml_module qs.Common "$fixtures"/{Theme,PopoutManager,SettingsData,Proc}.qml "$work"/{MediaOptions,PopoutMetrics,Log,LayerShell}.qml \
    "$dms/DCommon/Common/I18n.qml" "$dms"/Common/{ElevationShadow,Timing}.qml
qml_module qs.Modules.DDash "$fixtures/DashMetrics.qml"
qml_module qs.Modules.DBar "$fixtures/BarMetrics.qml"
qml_module qs.Modules.SurfaceWidgets "$dms/Modules/SurfaceWidgets/BarPill.qml"
ln -s "$dms/Common/QmlUtils.js" qs/Common/
qml_module qs.Modules.Plugins "$dms"/Modules/Plugins/{BasePill,PluginComponent,PluginSettings,PluginPopout,PopoutComponent,ToggleSetting,SliderSetting}.qml
qml_module qs.Services "$fixtures"/{MprisController,TrackArtService,LyricsService,PluginService,AudioService,PopoutService,DMSService}.qml \
    "$work"/{BlurService,BarWidgetService,CompositorService}.qml "$dms"/Services/{LyricsSubscription,LyricsController}.qml
qml_module qs.Widgets "$dms"/Widgets/{MediaArtBackdrop,MediaArtwork,DDivider,DSeekbar}.qml "$fixtures/DPopout.qml"

# Limit singleton initialization to the controls' dependencies, without starting desktop services.
mkdir -p qs/DCommon/Common
ln -s "$dms/DCommon/assets" qs/DCommon/
ln -s "$dms"/DCommon/Common/*.{qml,js} qs/DCommon/Common/
awk '$1 != "singleton" || $2 ~ /^(Appearance|Fonts|Host|I18n|Style|Timing|SpringSolver)$/' "$dms/DCommon/Common/qmldir" > qs/DCommon/Common/qmldir
mkdir -p qs/DCommon/Widgets
ln -s "$dms"/DCommon/Widgets/* qs/DCommon/Widgets/
ln -sfn "$fixtures/DDropdown.qml" qs/DCommon/Widgets/DDropdown.qml

unset QT_QPA_PLATFORMTHEME QT_STYLE_OVERRIDE DISPLAY WAYLAND_DISPLAY
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QML_DISABLE_DISK_CACHE=1
for scale in 1 1.25 2; do
    echo "QT_SCALE_FACTOR=$scale"
    QT_SCALE_FACTOR=$scale timeout 60s "$qt/qmltestrunner" -input "$input" -import "$work"
done
