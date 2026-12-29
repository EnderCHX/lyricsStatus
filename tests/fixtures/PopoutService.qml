pragma Singleton
import QtQuick

QtObject {
    property QtObject colorPickerModal: QtObject {
        property color selectedColor
        property string pickerTitle
        property var onColorSelectedCallback
        property bool opened: false
        function show(overlay) { opened = true; }
        function choose(color) {
            onColorSelectedCallback(color);
            opened = false;
            onColorSelectedCallback = null;
        }
    }
}
