import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import qs.Common

Scope {
    id: osd

    property real value: 0
    property bool active: false
    property int timeout: 1000
    property string _icon: ""
    property real brightness: 0
    property var iconUpdater: function() { return "" }

    function show() {
        osd.active = true
        hideTimer.restart()
        _icon = osd.iconUpdater()
    }
    
	Timer {
		id: hideTimer
		interval: osd.timeout
		onTriggered: osd.active = false
	}

	LazyLoader {
		active: osd.active

		PanelWindow {
			anchors.bottom: true
			margins.bottom: screen.height / 40
			exclusiveZone: 0

			implicitWidth: 400
			implicitHeight: 50
			color: "transparent"

			// An empty click mask prevents the window from blocking mouse events.
			mask: Region {}

			Rectangle {
				anchors.fill: parent
				radius: height / 2
				color: Theme.surface

				RowLayout {
					anchors {
						fill: parent
						leftMargin: 10
						rightMargin: 15
					}

					ColoredIcon {
					    width: 30
					    height: 30
				        source: _icon
				        brightness: osd.brightness
				        color: Theme.accent
					}

					Rectangle {
						Layout.fillWidth: true

						implicitHeight: 10
						radius: 20
						color: Theme.highlight

						Rectangle {
							anchors {
								left: parent.left
								top: parent.top
								bottom: parent.bottom
							}

							color: Theme.accent
							implicitWidth: parent.width * osd.value
							radius: parent.radius
						}
					}
				}
			}
		}
	}
}
