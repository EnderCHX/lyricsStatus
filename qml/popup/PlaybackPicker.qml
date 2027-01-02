pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "../audio"

Rectangle {
    id: picker

    required property PlayerAudio audio
    required property bool devices
    required property string label
    required property var selected
    required property var nameFor
    signal dismissed()
    // Match the DMS media panel, including its player exclusions and hidden outputs.
    readonly property var choices: {
        if (!devices)
            return MprisController.availablePlayers.filter(p => p && (p === picker.audio.activePlayer || !MprisController.isIdle(p)));
        if (!picker.audio.stream && !route.pending)
            return [];
        return AudioService.getAvailableSinks().filter(node => node && !node.isStream);
    }
    readonly property int rowHeight: Math.max(40, Math.ceil(Theme.fontSizeMedium * 1.6) + 2 * Theme.spacingS)

    OutputSwitch {
        id: route
        audio: picker.audio
        outputs: picker.choices
        onMoved: picker.dismissed()
    }

    implicitHeight: options.y + options.height + Theme.spacingXS
    color: Qt.alpha(Theme.cardSurface, 1)
    radius: Theme.spacingM
    Keys.onEscapePressed: dismissed()

    Component.onCompleted: {
        if (devices)
            AudioService.addRef();
        options.forceActiveFocus();
    }
    Component.onDestruction: if (devices) AudioService.removeRef()

    StyledText {
        id: heading
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM
        anchors.right: closeButton.left
        anchors.verticalCenter: closeButton.verticalCenter
        text: !picker.devices ? "收听来源" : route.pending ? "正在切换播放设备…"
            : route.failed ? "切换失败，请重试" : "播放设备（当前播放器）"
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.NoWrap
    }

    DActionButton {
        id: closeButton
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingXS
        y: Theme.spacingXS
        buttonSize: 32
        iconSize: 18
        iconName: "close"
        tooltipText: "关闭" + picker.label + "列表"
        onClicked: picker.dismissed()
    }

    DListView {
        id: options
        objectName: "playbackChoices"
        x: Theme.spacingXS
        y: closeButton.y + closeButton.height
        width: parent.width - 2 * x
        spacing: Theme.spacingXXS
        height: Math.min(5, Math.max(1, count)) * (picker.rowHeight + spacing) - spacing
        clip: true
        fadeEdges: false
        model: picker.choices
        currentIndex: Math.max(0, picker.choices.indexOf(picker.selected))
        Accessible.name: heading.text

        StyledText {
            anchors.centerIn: parent
            visible: options.count === 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: !picker.devices ? "暂无可用的播放器"
                : !AudioService.pipewireReady ? "暂无可用的播放设备"
                : picker.audio.pid < 0 ? "正在查找播放器…"
                : !picker.audio.candidates.length ? "未找到当前播放器的音频流"
                : !picker.audio.stream ? "无法区分多个播放音频流" : "暂无可用的播放设备"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        delegate: DListItem {
            id: choice
            required property int index
            required property var modelData
            readonly property string label: {
                const name = picker.nameFor(modelData);
                if (picker.devices)
                    return name;
                return [name, modelData?.trackTitle, modelData?.trackArtist].filter(Boolean).join(" · ");
            }
            width: options.width
            height: picker.rowHeight
            firstInGroup: index === 0
            lastInGroup: index === options.count - 1
            isSelected: modelData === picker.selected
            // ListView moves focus with the arrow keys without setting the button's visualFocus.
            border.width: activeFocus && !isSelected ? 2 : 0
            border.color: Theme.focusRingColor
            Accessible.name: caption.text
            tooltipText: caption.truncated ? caption.text : ""
            property var pressedStream
            onPressed: pressedStream = picker.audio.stream
            onClicked: {
                if (!modelData || !picker.choices.includes(modelData) || route.pending)
                    return;
                if (picker.devices && !isSelected) {
                    if (pressedStream === picker.audio.stream)
                        route.moveStream(modelData);
                    return;
                }
                if (!isSelected)
                    MprisController.setActivePlayer(modelData);
                picker.dismissed();
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spacingM
                anchors.rightMargin: Theme.spacingM
                spacing: Theme.spacingS

                DIcon {
                    name: picker.devices ? AudioService.sinkIcon(choice.modelData)
                        : choice.modelData?.isPlaying ? "equalizer" : "music_note"
                    size: 20
                    color: choice.contentColor
                }
                StyledText {
                    id: caption
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: choice.label.replace(/\s+/g, " ")
                    color: choice.contentColor
                    font.pixelSize: Theme.fontSizeMedium
                    wrapMode: Text.NoWrap
                }
                DIcon {
                    visible: choice.isSelected
                    name: "check"
                    size: 20
                    color: choice.contentColor
                }
            }
        }
    }
}
