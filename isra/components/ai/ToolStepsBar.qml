pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.style
import qs.icons

Column {
    id: root

    property var toolSteps: []
    property real maxWidth: 600
    readonly property real contentWidth: Math.min(root.maxWidth, stepsFlow.childrenRect.width)

    width: root.maxWidth
    Flow {
        id: stepsFlow
        width: root.maxWidth
        spacing: 6

        Repeater {
            model: root.toolSteps

            Item {
                id: chipWrap
                required property var modelData
                required property int index

                readonly property string status: modelData?.status ?? "running"
                readonly property bool isRunning: status === "running"
                readonly property bool isStepError: status === "error"
                readonly property string iconName: modelData?.icon || "function"
                readonly property string labelText: modelData?.label ?? modelData?.name ?? ""
                readonly property string summaryText: isRunning ? "" : String(modelData?.summary ?? "")

                width: chipBg.width
                height: chipBg.height
                opacity: 1
                scale: 1

                Component.onCompleted: {
                    chipWrap.opacity = 0;
                    chipWrap.scale = 0.93;
                    enterAnim.start();
                }

                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation {
                        target: chipWrap
                        property: "opacity"
                        to: 1
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: chipWrap
                        property: "scale"
                        to: 1
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    id: chipBg

                    property real pulseAlpha: 0.45

                    SequentialAnimation on pulseAlpha {
                        running: chipWrap.visible && chipWrap.isRunning
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.78; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.30; duration: 700; easing.type: Easing.InOutSine }
                    }

                    height: 28
                    radius: height / 2
                    width: Math.min(chipRow.implicitWidth + 14, root.maxWidth)
                    border.width: 1

                    readonly property color baseSurface: Qt.alpha(Colors.md3.surface_container_high, Config.blurOpacity)

                    color: {
                        if (chipWrap.isStepError)
                            return Qt.alpha(Colors.md3.error_container, Config.blurOpacity);
                        if (chipWrap.isRunning)
                            return Qt.tint(baseSurface, Qt.alpha(Colors.md3.primary, 0.09));
                        return baseSurface;
                    }

                    border.color: {
                        if (chipWrap.isStepError)
                            return Qt.alpha(Colors.md3.error, 0.45);
                        if (chipWrap.isRunning)
                            return Qt.alpha(Colors.md3.primary, chipBg.pulseAlpha);
                        return Qt.alpha(Colors.md3.outline_variant, 0.8);
                    }

                    Behavior on color {
                        ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        id: chipRow
                        anchors {
                            verticalCenter: parent.verticalCenter
                            left: parent.left
                            right: parent.right
                            leftMargin: 4
                            rightMargin: chipWrap.summaryText !== "" ? 5 : 10
                        }
                        spacing: 6

                        Rectangle {
                            id: iconWell
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            radius: 10
                            color: {
                                if (chipWrap.isStepError)
                                    return Qt.alpha(Colors.md3.error, 0.18);
                                if (chipWrap.isRunning)
                                    return Qt.alpha(Colors.md3.primary, 0.18);
                                return Qt.alpha(Colors.md3.primary, 0.12);
                            }

                            Behavior on color {
                                ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }

                            LoadingSpinner {
                                anchors.centerIn: parent
                                visible: chipWrap.isRunning
                                size: 12
                                running: chipWrap.visible && chipWrap.isRunning
                                color: Colors.md3.primary
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: !chipWrap.isRunning
                                name: chipWrap.isStepError ? "close" : chipWrap.iconName
                                iconSize: 12
                                transitionType: "none"
                                color: chipWrap.isStepError ? Colors.md3.error : Colors.md3.primary
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: chipWrap.labelText
                            elide: Text.ElideRight
                            color: chipWrap.isStepError ? Colors.md3.on_error_container : Colors.md3.on_surface
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.family: Config.fontFamily
                        }

                        Rectangle {
                            visible: chipWrap.summaryText !== ""
                            Layout.preferredHeight: 18
                            Layout.preferredWidth: Math.min(summaryLbl.implicitWidth + 12, 130)
                            radius: 9
                            color: chipWrap.isStepError
                                ? Qt.alpha(Colors.md3.error, 0.16)
                                : Qt.alpha(Colors.md3.on_surface, 0.07)

                            Text {
                                id: summaryLbl
                                anchors {
                                    verticalCenter: parent.verticalCenter
                                    left: parent.left
                                    right: parent.right
                                    leftMargin: 6
                                    rightMargin: 6
                                }
                                text: chipWrap.summaryText
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                color: chipWrap.isStepError ? Colors.md3.error : Colors.md3.on_surface_variant
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.family: Config.fontFamily
                            }
                        }
                    }
                }
            }
        }
    }
}
