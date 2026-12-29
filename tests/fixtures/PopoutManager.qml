pragma Singleton
import QtQuick

QtObject {
    property var current: null
    function requestPopout(popout, tabIndex, triggerId) {
        if (current && current !== popout)
            current.close();
        current = popout;
        popout.shouldBeVisible = !popout.shouldBeVisible;
    }
}
