pragma Singleton
import Quickshell

Singleton {
    property var current: null

    function show(panel) {
        if (current && current !== panel)
            current.close();
        current = panel;
    }
}
