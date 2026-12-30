pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    FileView {
        id: themeFile
        path: Quickshell.env("QS_FLAKE_THEME_FILE")
        blockLoading: true
    }

    readonly property var palette: JSON.parse(themeFile.text())

    // Font
    readonly property string fontFamily: palette.fontFamily
    property int fontSize: 14

    // Width of the vertical bar; panels sit just clear of it.
    property int barWidth: 32

    // Semantic aliases
    readonly property color background: palette.background
    readonly property color surface: palette.surface
    readonly property color highlight: palette.selection
    readonly property color muted: palette.base04
    readonly property color foreground: palette.text
    readonly property color primary: palette.primary
    readonly property color accent: palette.accent
    readonly property color success: palette.success
    readonly property color warning: palette.warning
    readonly property color danger: palette.error
    readonly property color base04: palette.base04
}
