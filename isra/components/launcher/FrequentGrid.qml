pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.style
import qs.icons
import qs.components

Item {
    id: root

    property var apps: []
    property real cornerRadius: 28
    signal launchRequested(var entry)

    readonly property int _slots: 5
    readonly property real _tileW: (width - 12 - 6 * (_slots - 1)) / _slots

    ListView {
        id: list
        x: 6
        y: 6
        width: parent.width - 12
        height: root.height - 12
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.apps
        ScrollFade { fade: 18 }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse
            onWheel: e => list.contentX = Math.max(0, Math.min(list.contentWidth - list.width, list.contentX - (e.angleDelta.y + e.angleDelta.x)))
        }

        delegate: Rectangle {
                id: tile
                required property var modelData
                required property int index

                width: root._tileW
                height: root.height - 12
                radius: Math.max(12, root.cornerRadius - 6)
                color: ma.containsMouse ? Colors.md3.secondary_container : Config.dim(Colors.md3.surface_container_high)

                Behavior on color {
                    ColorAnimation {
                        duration: 150
                    }
                }

                scale: ma.pressed ? 0.97 : 1.0
                Behavior on scale {
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }

                Column {
                    anchors {
                        left: parent.left
                        right: parent.right
                        leftMargin: 6
                        rightMargin: 6
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 6

                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 32
                        height: 32
                        readonly property string iconName: tile.modelData.icon ?? ""
                        IconImage {
                            anchors.fill: parent
                            asynchronous: true
                            visible: parent.iconName !== ""
                            source: Quickshell.iconPath(parent.iconName, true)
                        }
                        MaterialIcon {
                            anchors.centerIn: parent
                            visible: parent.iconName === ""
                            name: "grid-view"
                            iconSize: 24
                            color: Colors.md3.primary
                        }
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.name ?? ""
                        color: ma.containsMouse ? Colors.md3.on_secondary_container : Colors.md3.on_surface_variant
                        font.pixelSize: 11
                        font.family: Config.fontFamily
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.launchRequested(tile.modelData)
                }

                Tooltip {
                    text: tile.index < 9 ? "Alt+" + (tile.index + 1) : ""
                }
            }
    }
}
