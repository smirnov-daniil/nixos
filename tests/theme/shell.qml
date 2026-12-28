import Quickshell
import QtQuick
import qs.Common

ShellRoot {
    Component.onCompleted: {
        if (Qt.colorEqual(Theme.warning, "#01aBcD")
                && Qt.colorEqual(Theme.primary, Quickshell.env("EXPECTED_PRIMARY"))
                && Theme.fontFamily === Quickshell.env("EXPECTED_MONO"))
            console.log("theme loaded");
        Qt.callLater(Qt.quit);
    }
}
