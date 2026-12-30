import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Services
import qs.Widgets

Variants {
    id: root

    // Panels owned by shell.qml, shared by all screens' bars.
    required property var calendar
    required property var controlCenter
    required property var notificationHistory
    required property var sessionMenu

    model: Quickshell.screens

    PanelWindow {
        id: barWindow

        required property var modelData
        screen: modelData

        IdleInhibitor {
            window: barWindow
            enabled: SystemActions.idleInhibited
        }

        anchors {
            top: true
            left: true
            bottom: true
        }

        implicitWidth: Theme.barWidth
        color: Theme.background

        ColumnLayout {
            anchors.fill: parent

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 6
                spacing: 2

                Workspaces {
                    output: barWindow.screen.name
                }
            }

            Item {
                Layout.fillHeight: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 6
                spacing: 4

                BarIcon {
                    Layout.fillWidth: true
                    visible: tray.items.length > 3
                    glyph: tray.expanded ? "⌄" : "⌃"
                    Accessible.name: tray.expanded ? "Collapse tray" : "Expand tray"
                    onClicked: tray.expanded = !tray.expanded
                }

                Tray {
                    id: tray
                }

                BarIcon {
                    Layout.fillWidth: true
                    visible: Capture.audio || Capture.video
                    glyph: Capture.audio ? "microphone-sensitivity-high" : "camera-video"
                    color: Theme.warning
                    Accessible.name: Capture.description
                    onClicked: root.controlCenter.openTab("audio")
                }

                BarIcon {
                    Layout.fillWidth: true
                    visible: SystemActions.idleInhibited
                    glyph: "preferences-desktop-screensaver"
                    color: Theme.warning
                    Accessible.name: "Resume idle lock"
                    onClicked: SystemActions.idleInhibited = false
                }

                BarIcon {
                    Layout.fillWidth: true
                    visible: Media.available
                    glyph: Media.activePlayer?.isPlaying ? "media-playback-start" : "media-playback-pause"
                    color: Media.activePlayer?.isPlaying ? Theme.accent : Theme.muted
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton)
                            Media.activePlayer?.togglePlaying();
                        else if (mouse.button === Qt.RightButton)
                            Media.activePlayer?.next();
                        else
                            root.controlCenter.openTab("audio");
                    }
                }

                BarIcon {
                    Layout.fillWidth: true
                    visible: SystemActions.recording || Compositor.screenCasting
                    glyph: SystemActions.recording ? "media-record" : "camera-photo"
                    color: Theme.danger
                    onClicked: {
                        if (SystemActions.recording)
                            SystemActions.toggleRecording();
                    }
                }

                BarIcon {
                    Layout.fillWidth: true
                    visible: Compositor.kbLayout !== ""
                    glyph: Compositor.kbLayout
                    // Two letters at 10px in base03 were the least legible
                    // thing on the bar; bold, a size up, and readable in both
                    // states rather than only when the layout is non-default.
                    size: 12
                    bold: true
                    color: Compositor.kbLayoutIdx === 0 ? Theme.foreground : Theme.warning
                }

                Loader {
                    Layout.fillWidth: true
                    active: !!root.notificationHistory
                    visible: active
                    sourceComponent: BarIcon {
                        glyph: Notifs.effectiveDnd ? "notifications-disabled" : (Notifs.history.length > 0 ? "notifications-unread" : "dialog-information")
                        color: Notifs.effectiveDnd
                            ? Theme.warning
                            : (Notifs.history.length > 0 ? Theme.foreground : Theme.muted)
                        // Right click toggles do-not-disturb.
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                Notifs.toggleDnd();
                            else
                                root.notificationHistory.toggle();
                        }
                    }
                }

                Battery {}

                Clock {
                    onClicked: root.calendar.toggle()
                }

                QuickSettings {
                    controlCenter: root.controlCenter
                }

                // BarIcon {
                //     Layout.fillWidth: true
                //     glyph: "󰐥"
                //     color: Theme.danger
                //     onClicked: root.sessionMenu.toggle()
                // }
            }
        }
    }
}
