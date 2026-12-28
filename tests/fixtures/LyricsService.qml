pragma Singleton
import QtQuick

QtObject {
    property bool allowed: true
    property int refs: 0
    property var controller: ({})

    function addRef() { refs++; }
    function removeRef() { refs--; }
}
