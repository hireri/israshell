import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell

import qs.style
import qs.components

Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property int maxWidth: 860
    default property alias content: body.data

    property string pageId: ""
    readonly property bool settingsPage: true

    property bool active: false

    onActiveChanged: if (active)
        flick.contentY = 0

    function reveal(item, h) {
        const top = item.mapToItem(flick.contentItem, 0, 0).y;
        const y = Math.max(0, Math.min(top - 8, Math.max(flick.contentY, top + h + 16 - flick.height)));
        if (y === flick.contentY)
            return;
        revealAnim.to = y;
        revealAnim.restart();
    }

    NumberAnimation {
        id: revealAnim
        target: flick
        property: "contentY"
        duration: 300
        easing.type: Easing.OutCubic
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: inner.implicitHeight
        clip: true

        interactive: true
        boundsBehavior: Flickable.DragAndOvershootBounds

        flickDeceleration: 4000
        maximumFlickVelocity: 2200

        ScrollFade {}

        WheelHandler {
            onWheel: event => {
                flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY - event.angleDelta.y * 0.5));
            }
        }

        MouseArea {
            width: flick.width
            height: header.y + header.height + 16
            onPressed: root.QsWindow.window?.startSystemMove()
        }

        ColumnLayout {
            id: inner
            width: Math.min(flick.width, root.maxWidth)
            x: (flick.width - width) / 2
            spacing: 0

            ColumnLayout {
                id: header
                Layout.fillWidth: true
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                Layout.topMargin: 28
                Layout.bottomMargin: 16
                spacing: 4

                Text {
                    text: root.title
                    font.family: Config.fontFamily
                    font.pixelSize: 24
                    font.letterSpacing: -0.3
                    color: Colors.md3.on_surface
                }

                Text {
                    text: root.subtitle
                    font.family: Config.fontFamily
                    font.pixelSize: 12
                    color: Colors.md3.outline
                    visible: root.subtitle !== ""
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Colors.md3.outline_variant
                opacity: 0.5
            }

            ColumnLayout {
                id: body
                Layout.fillWidth: true
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                Layout.topMargin: 20
                Layout.bottomMargin: 28
                spacing: 16
            }
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
        }
    }
}
