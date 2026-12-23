pragma ComponentBehavior: Bound

import QtQuick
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

    function _citationLabel(c): string {
        const title = (c?.title ?? "").trim();
        const url = (c?.url ?? "").trim();
        if (title !== "" && title !== url)
            return title;
        const m = /^https?:\/\/(?:www\.)?([^\/?#]+)/i.exec(url);
        return m ? m[1] : (title || url);
    }

    implicitWidth: root.isError
        ? errorCard.implicitWidth
        : Math.min(root.maxWidth, Math.max(
            toolStepsFlow.visible ? toolStepsFlow.childrenRect.width : 0,
            markdown.visible ? markdown.width : 0,
            citationsFlow.visible ? citationsFlow.childrenRect.width : 0))
    implicitHeight: root.isError ? errorCard.implicitHeight : contentCol.implicitHeight

    Column {
        id: contentCol
        visible: !root.isError
        spacing: 8

        Flow {
            id: toolStepsFlow
            visible: root.toolSteps.length > 0
            width: root.maxWidth
            spacing: 6

            Repeater {
                model: root.toolSteps

                Rectangle {
                    id: stepPill
                    required property var modelData
                    readonly property string status: modelData?.status ?? "running"
                    readonly property bool isRunning: status === "running"
                    readonly property bool isStepError: status === "error"

                    height: 24
                    radius: height / 2
                    width: Math.min(stepRow.implicitWidth + 18, root.maxWidth)
                    color: stepPill.isStepError
                        ? Qt.alpha(Colors.md3.error_container, Config.blurOpacity)
                        : Qt.alpha(Colors.md3.surface_container_high, Config.blurOpacity)
                    border.width: 1
                    border.color: stepPill.isStepError
                        ? Qt.alpha(Colors.md3.error, 0.4)
                        : (stepPill.isRunning ? Qt.alpha(Colors.md3.primary, 0.45) : Colors.md3.outline_variant)

                    Row {
                        id: stepRow
                        anchors.centerIn: parent
                        spacing: 6

                        LoadingSpinner {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: stepPill.isRunning
                            size: 12
                            running: stepPill.visible && stepPill.isRunning
                            color: Colors.md3.primary
                        }

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !stepPill.isRunning
                            name: stepPill.isStepError ? "close" : "check"
                            iconSize: 12
                            transitionType: "none"
                            color: stepPill.isStepError ? Colors.md3.error : Colors.md3.primary
                        }

                        Text {
                            id: stepLabel
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, Math.max(60, root.maxWidth - 44 - stepSummary.width))
                            text: stepPill.modelData?.label ?? stepPill.modelData?.name ?? ""
                            elide: Text.ElideRight
                            color: stepPill.isStepError ? Colors.md3.on_error_container : Colors.md3.on_surface_variant
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.family: Config.fontFamily
                        }

                        Text {
                            id: stepSummary
                            anchors.verticalCenter: parent.verticalCenter
                            visible: text !== ""
                            width: Math.min(implicitWidth, 140)
                            text: stepPill.isRunning ? "" : (stepPill.modelData?.summary ?? "")
                            elide: Text.ElideRight
                            color: stepPill.isStepError ? Colors.md3.error : Colors.md3.on_surface_variant
                            opacity: 0.7
                            font.pixelSize: 11
                            font.family: Config.fontFamily
                        }
                    }
                }
            }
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
                    id: chip
                    required property var modelData
                    readonly property real maxChipWidth: Math.min(200, root.maxWidth)

                    height: 24
                    radius: height / 2
                    width: Math.min(chipRow.implicitWidth + 16, chip.maxChipWidth)
                    color: chipMa.containsMouse
                        ? Qt.alpha(Colors.md3.surface_container_highest, Config.blurOpacity)
                        : Qt.alpha(Colors.md3.surface_container, Config.blurOpacity)
                    border.width: 1
                    border.color: chipMa.containsMouse ? Colors.md3.outline : Colors.md3.outline_variant

                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 5

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "earth"
                            iconSize: 12
                            transitionType: "none"
                            color: Colors.md3.primary
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, chip.maxChipWidth - 33)
                            text: root._citationLabel(chip.modelData)
                            elide: Text.ElideRight
                            color: Colors.md3.on_surface_variant
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.family: Config.fontFamily
                        }
                    }

                    MouseArea {
                        id: chipMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (chip.modelData?.url)
                                Qt.openUrlExternally(chip.modelData.url);
                        }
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

            Behavior on color {
                ColorAnimation {
                    duration: 150
                }
            }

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
