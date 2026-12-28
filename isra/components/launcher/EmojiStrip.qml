pragma ComponentBehavior: Bound
import QtQuick
import qs.style
import qs.components

Item {
    id: root

    property var categories: []
    property string active: ""

    signal sectionPicked(string id)

    readonly property real _step: 48

    implicitHeight: 52
    height: implicitHeight

    Rectangle {
        x: Math.round((parent.width - width) / 2)
        y: 6
        width: root._step * root.categories.length
        height: 40
        radius: 20
        color: Config.dim(Colors.md3.surface_container_high)

        SlidingIndicator {
            index: root.categories.findIndex(c => c.id === root.active)
            step: root._step
            inset: 4
            color: Colors.md3.secondary_container
        }

        Row {
            Repeater {
                model: root.categories

                Item {
                    id: cat
                    required property var modelData
                    width: root._step
                    height: 40

                    Text {
                        anchors.centerIn: parent
                        text: cat.modelData.icon
                        font.pixelSize: 18
                        font.family: Config.fontFamily
                        opacity: ma.containsMouse || cat.modelData.id === root.active ? 1.0 : 0.65
                        scale: ma.pressed ? 0.85 : 1.0
                        Behavior on opacity {
                            NumberAnimation {
                                duration: 120
                            }
                        }
                        Behavior on scale {
                            NumberAnimation {
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sectionPicked(cat.modelData.id)
                    }
                    Tooltip {
                        text: cat.modelData.name
                    }
                }
            }
        }
    }
}
