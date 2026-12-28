pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.components
import qs.style
import qs.services
import qs.icons

Item {
    id: root

    property string text: ""
    property var toolSteps: []
    property var citations: []
    property bool isError: false
    property real maxWidth: 600

    implicitWidth: root.isError
        ? errorCard.implicitWidth
        : Math.min(root.maxWidth, Math.max(
            toolStepsBar.visible ? toolStepsBar.contentWidth : 0,
            markdown.visible ? markdown.width : 0,
            citationsFlow.visible ? citationsFlow.childrenRect.width : 0))
    implicitHeight: root.isError ? errorCard.implicitHeight : contentCol.implicitHeight

    Column {
        id: contentCol
        visible: !root.isError
        spacing: 8

        ToolStepsBar {
            id: toolStepsBar
            visible: root.toolSteps.length > 0
            toolSteps: root.toolSteps
            maxWidth: root.maxWidth
        }

        MarkdownView {
            id: markdown
            visible: root.text !== ""
            text: root.text
            maxWidth: root.maxWidth
            textColor: Colors.md3.on_surface
            fontSize: 15

            layer.enabled: !root.isError && markdown.visible
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowBlur: 0.5
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 2
                shadowColor: Qt.alpha(Colors.md3.background, 0.95)
            }
        }

        Flow {
            id: citationsFlow
            visible: root.citations.length > 0
            width: root.maxWidth
            spacing: 6

            Repeater {
                model: root.citations

                Rectangle {
                    id: citeChip
                    required property var modelData
                    readonly property bool hovered: citeMa.containsMouse

                    height: 28
                    radius: height / 2
                    width: Math.min(citeRow.implicitWidth + 14, Math.min(220, root.maxWidth))
                    border.width: 1
                    color: hovered
                        ? Qt.alpha(Colors.md3.surface_container_highest, Config.blurOpacity)
                        : Qt.alpha(Colors.md3.surface_container, Config.blurOpacity)
                    border.color: hovered ? Qt.alpha(Colors.md3.primary, 0.45) : Qt.alpha(Colors.md3.outline_variant, 0.8)

                    Behavior on color {
                        ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        id: citeRow
                        anchors {
                            verticalCenter: parent.verticalCenter
                            left: parent.left
                            right: parent.right
                            leftMargin: 4
                            rightMargin: 8
                        }
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            radius: 10
                            color: Qt.alpha(Colors.md3.secondary, citeChip.hovered ? 0.22 : 0.14)

                            Behavior on color {
                                ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                name: "earth"
                                iconSize: 12
                                transitionType: "none"
                                color: Colors.md3.secondary
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: citeChip.modelData?.label || citeChip.modelData?.title || citeChip.modelData?.url || ""
                            elide: Text.ElideRight
                            color: Colors.md3.on_surface
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.family: Config.fontFamily
                        }

                        MaterialIcon {
                            name: "arrow-outward"
                            iconSize: 11
                            transitionType: "none"
                            color: Colors.md3.on_surface_variant
                            opacity: citeChip.hovered ? 0.95 : 0.45

                            Behavior on opacity {
                                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }
                        }
                    }

                    MouseArea {
                        id: citeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (citeChip.modelData?.url) Qt.openUrlExternally(citeChip.modelData.url)
                    }
                }
            }
        }
    }

    Rectangle {
        id: errorCard
        visible: root.isError

        readonly property real textLimit: root.maxWidth - 28

        implicitWidth: Math.min(Math.max(errorText.width, retryBtn.visible ? retryBtn.width : 0) + 28, root.maxWidth)
        implicitHeight: errorText.height + (retryBtn.visible ? retryBtn.height + 10 : 0) + 24

        radius: 14
        color: Qt.alpha(Colors.md3.error_container, Config.blurOpacity)
        border.width: 1
        border.color: Qt.alpha(Colors.md3.error, 0.4)

        SelectableText {
            id: errorText
            x: 14
            y: 12
            width: Math.min(implicitWidth, errorCard.textLimit)
            text: root.text
            textFormat: TextEdit.PlainText
            color: Colors.md3.on_error_container
            font.pixelSize: 14
        }

        Rectangle {
            id: retryBtn
            visible: AiAssistantService.canRetry
            x: 14
            y: errorText.y + errorText.height + 10
            width: retryRow.implicitWidth + 20
            height: 26
            radius: height / 2
            color: retryMa.containsMouse ? Colors.md3.error : "transparent"
            border.width: 1
            border.color: Qt.alpha(Colors.md3.error, 0.5)

            readonly property color contentColor: retryMa.containsMouse ? Colors.md3.on_error : Colors.md3.on_error_container

            Behavior on color { ColorAnimation { duration: 150 } }

            Row {
                id: retryRow
                anchors.centerIn: parent
                spacing: 5

                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "restart"
                    iconSize: 13
                    transitionType: "none"
                    color: retryBtn.contentColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Localization.t("aiAssistant.retry")
                    color: retryBtn.contentColor
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.family: Config.fontFamily
                }
            }

            MouseArea {
                id: retryMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: AiAssistantService.retry()
            }
        }
    }
}
