#!/usr/bin/env bash
# Run ./tests/run.sh with DMS running. Set QT_BIN_DIR if Qt 6 tools are elsewhere.
set -euo pipefail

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
"$qt/qmllint" -W 0 -I "$modules" -I /usr/share/dux-qt-runtime/qml LyricsStatus.qml LyricsStatusSettings.qml

# Use DMS's controls and layout, but isolate settings, playback and translation requests.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp LyricsStatus.qml LyricsStatusSettings.qml tests/tst_popup.qml "$work"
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

printf 'import QtQuick\nQtObject { default property list<QtObject> data }\n' > Singleton.qml
printf 'import QtQuick\nRectangle { clip: true }\n' > ClippingRectangle.qml
qml_module Quickshell "$work/Singleton.qml"
qml_module Quickshell.Widgets "$work/ClippingRectangle.qml"
qml_module Quickshell.Io "$fixtures"/{Process,ProcessLog,StdioCollector}.qml
qml_module Quickshell.Services.Mpris "$fixtures/MprisPlayer.qml"
# Exercise the installed LyricsController's seek and clock logic without a backend.
printf 'pragma Singleton\nimport QtQuick\nQtObject { property var enabledLyricsProviders: [] }\n' > MediaOptions.qml
printf 'pragma Singleton\nimport QtQuick\nQtObject { property var capabilities: ["lyrics"]; property bool isConnected: false }\n' > DMSService.qml
qml_module qs.Common "$fixtures/Theme.qml" "$work/MediaOptions.qml"
qml_module qs.Modules.DDash "$fixtures/DashMetrics.qml"
ln -s "$dms/Common/QmlUtils.js" qs/Common/
qml_module qs.Modules.Plugins "$fixtures"/Plugin{Component,Settings}.qml "$dms"/Modules/Plugins/{PopoutComponent,ToggleSetting,SliderSetting}.qml
qml_module qs.Services "$fixtures"/{MprisController,TrackArtService,LyricsService}.qml \
    "$work/DMSService.qml" "$dms"/Services/{LyricsSubscription,LyricsController}.qml
qml_module qs.Widgets "$dms/Widgets/MediaArtBackdrop.qml"

# Limit singleton initialization to the controls' dependencies, without starting desktop services.
mkdir -p qs/DCommon/Common
ln -s "$dms"/DCommon/Common/*.{qml,js} qs/DCommon/Common/
awk '$1 != "singleton" || $2 ~ /^(Appearance|Fonts|Host|I18n|Style|Timing|SpringSolver)$/' "$dms/DCommon/Common/qmldir" > qs/DCommon/Common/qmldir
ln -s "$dms/DCommon/Widgets" qs/DCommon/Widgets

unset QT_QPA_PLATFORMTHEME QT_STYLE_OVERRIDE DISPLAY WAYLAND_DISPLAY
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QML_DISABLE_DISK_CACHE=1
for scale in 1 1.25 2; do
    echo "QT_SCALE_FACTOR=$scale"
    QT_SCALE_FACTOR=$scale timeout 30s "$qt/qmltestrunner" -input tst_popup.qml -import "$work"
done
