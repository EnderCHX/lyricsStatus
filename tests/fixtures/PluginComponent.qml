import QtQuick

Item {
    property string pluginId
    property var pluginData: ({})
    property int barThickness: 42
    property var barConfig: null
    property Component horizontalBarPill
    property Component verticalBarPill
    property int popoutWidth
    property Component popoutContent
}
