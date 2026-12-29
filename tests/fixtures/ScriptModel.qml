import QtQuick

// The alignment button group uses a static array of option objects.
ListModel {
    property var values: []
    onValuesChanged: {
        clear();
        for (const option of values)
            append({modelData: option});
    }
}
