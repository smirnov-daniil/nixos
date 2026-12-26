import Quickshell
import QtQuick
import qs.Common

ShellRoot {
    readonly property bool loaded: Qt.colorEqual(Theme.warning, "#01aBcD")

    onLoadedChanged: {
        if (loaded && Theme.fontFamily === Quickshell.env("EXPECTED_MONO")) {
            console.log("theme loaded");
            Qt.quit();
        }
    }
}
