pragma Singleton
import QtQuick

QtObject {
    property QtObject nodes: QtObject { property var values: [] }
    property QtObject links: QtObject { property var values: [] }
}
