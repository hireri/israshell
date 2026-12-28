pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.style
import qs.services
import qs.components
import qs.icons

Rectangle {
    id: card

    required property var entry
    required property var tags
    required property bool isRenaming
    required property bool isConfirmingDelete
    required property bool canApply

    signal applyRequested()
    signal overwriteRequested()
    signal duplicateRequested()
    signal deleteRequested()
    signal renameStarted()
    signal renameCommitted(string newName)
    signal renameCancelled()

    readonly property bool isCurrent: ConfigPresetService.activePresetPath !== "" && ConfigPresetService.activePresetPath === entry.path
    readonly property bool isModified: isCurrent && ConfigPresetService.activeModified
    readonly property bool isExactActive: isCurrent && !isModified
    readonly property color accentColor: isModified ? Colors.md3.tertiary : Colors.md3.primary
    readonly property var previewPalette: entry.preview?.palette ?? null
    property string _renameDraft: ""

    onIsRenamingChanged: {
        if (isRenaming) {
            _renameDraft = entry.name;
            inlineRenameField.text = entry.name;
            Qt.callLater(() => inlineRenameField.focusField());
        }
    }

    implicitHeight: cardCol.implicitHeight + 20
    radius: 20
    color: Config.dim(Colors.md3.surface_container)
    border.width: (isCurrent || isRenaming) ? 1.5 : 0
    border.color: isRenaming ? Colors.md3.primary : accentColor

    Behavior on color { ColorAnimation { duration: 150 } }
    Behavior on border.color { ColorAnimation { duration: 150 } }

    component StatusPill: Rectangle {
        id: pill
        property string iconName: ""
        required property string label
        required property color fillColor
        required property color textColor
        property string tooltipText: ""

        height: 22
        width: pillRow.implicitWidth + (iconName !== "" ? 14 : 16)
        radius: 11
        color: fillColor

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 4

            MaterialIcon {
                visible: pill.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: pill.iconName
                iconSize: 12
                color: pill.textColor
                transitionType: "none"
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.label
                font.family: Config.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: pill.textColor
            }
        }

        Tooltip {
            visible: pill.tooltipText !== ""
            text: pill.tooltipText
        }
    }

    component CardIconButton: Rectangle {
        id: iconBtn
        required property string iconName
        property string tooltipText: ""
        property bool activeFill: false
        property bool canClick: !ConfigPresetService.busy
        property real leftRadius: 16
        property real rightRadius: 16
        signal activated()

        implicitWidth: 32
        implicitHeight: 32
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        topLeftRadius: leftRadius
        bottomLeftRadius: leftRadius
        topRightRadius: rightRadius
        bottomRightRadius: rightRadius
        color: activeFill
            ? Colors.md3.primary
            : (iconBtnMouse.containsMouse
                ? Config.dim(Colors.md3.surface_container_highest)
                : Config.dim(Colors.md3.surface_container_high))
        opacity: canClick ? 1.0 : 0.38
        Behavior on color { ColorAnimation { duration: 120 } }

        MaterialIcon {
            anchors.centerIn: parent
            name: iconBtn.iconName
            iconSize: 16
            color: iconBtn.activeFill
                ? Colors.md3.on_primary
                : (iconBtnMouse.containsMouse ? Colors.md3.on_surface : Colors.md3.on_surface_variant)
            transitionType: "none"
        }

        Tooltip { text: iconBtn.tooltipText }

        MouseArea {
            id: iconBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: iconBtn.canClick
            cursorShape: Qt.PointingHandCursor
            onClicked: iconBtn.activated()
        }
    }

    ColumnLayout {
        id: cardCol
        anchors { fill: parent; margins: 10 }
        spacing: 12

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(116, Math.round(width * 9 / 16))

            PresetPreview {
                anchors.fill: parent
                preview: card.entry.preview
                radius: 14
            }

            StatusPill {
                anchors { top: parent.top; right: parent.right; margins: 8 }
                visible: card.isCurrent
                iconName: card.isModified ? "edit" : "check"
                label: card.isModified ? Localization.t("presetsPage.modified") : Localization.t("presetsPage.active")
                fillColor: card.isModified ? Colors.md3.tertiary_container : Colors.md3.primary
                textColor: card.isModified ? Colors.md3.on_tertiary_container : Colors.md3.on_primary
            }

            StatusPill {
                anchors { top: parent.top; right: parent.right; margins: 8 }
                visible: !card.isCurrent && card.entry.hasWallpaper && !card.entry.wallExists
                iconName: "error"
                label: Localization.t("presetsPage.tag_missing_wallpaper")
                fillColor: Colors.md3.error_container
                textColor: Colors.md3.on_error_container
                tooltipText: Localization.t("presetsPage.tooltip_missing_wallpaper")
            }

            StatusPill {
                anchors { top: parent.top; right: parent.right; margins: 8 }
                visible: !card.isCurrent && !(card.entry.hasWallpaper && !card.entry.wallExists) && card.entry.isLegacy
                label: Localization.t("presetsPage.tag_legacy")
                fillColor: Qt.alpha(Colors.md3.surface_container, 0.9)
                textColor: Colors.md3.on_surface_variant
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            spacing: 3

            RowLayout {
                visible: !card.isRenaming
                Layout.fillWidth: true
                spacing: 8

                Item {
                    visible: card.previewPalette !== null
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        height: parent.height / 2
                        topLeftRadius: 7
                        topRightRadius: 7
                        color: card.previewPalette?.primary ?? "transparent"
                    }
                    Rectangle {
                        anchors { bottom: parent.bottom; left: parent.left }
                        width: parent.width / 2
                        height: parent.height / 2
                        bottomLeftRadius: 7
                        color: card.previewPalette?.secondary ?? "transparent"
                    }
                    Rectangle {
                        anchors { bottom: parent.bottom; right: parent.right }
                        width: parent.width / 2
                        height: parent.height / 2
                        bottomRightRadius: 7
                        color: card.previewPalette?.tertiary ?? "transparent"
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: card.entry.name
                    font.family: Config.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Colors.md3.on_surface
                    elide: Text.ElideRight
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: ConfigPresetService.nowTick >= 0 ? ConfigPresetService.relativeTime(card.entry.mtime) : ""
                    font.family: Config.fontFamily
                    font.pixelSize: 11
                    color: Colors.md3.outline
                }
            }

            RowLayout {
                visible: card.isRenaming
                Layout.fillWidth: true
                spacing: 6

                TextInputField {
                    id: inlineRenameField
                    Layout.fillWidth: true
                    implicitHeight: 32
                    fontSize: 13
                    monospace: false
                    placeholder: Localization.t("presetsPage.rename_placeholder")
                    onEdited: t => card._renameDraft = t
                    onAccepted: if (card._renameDraft.trim() !== "") card.renameCommitted(card._renameDraft)
                    onEscaped: card.renameCancelled()
                }

                CardIconButton {
                    iconName: "check"
                    tooltipText: Localization.t("presetsPage.save_name")
                    activeFill: true
                    canClick: card._renameDraft.trim() !== "" && !ConfigPresetService.busy
                    onActivated: card.renameCommitted(card._renameDraft)
                }

                CardIconButton {
                    iconName: "close"
                    tooltipText: Localization.t("presetsPage.cancel_rename")
                    canClick: true
                    onActivated: card.renameCancelled()
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 3
                spacing: 5

                Repeater {
                    model: card.tags

                    Rectangle {
                        required property string modelData
                        height: 22
                        width: tagLabel.implicitWidth + 14
                        radius: 8
                        color: Config.dim(Colors.md3.surface_container_high)

                        Text {
                            id: tagLabel
                            anchors.centerIn: parent
                            text: parent.modelData
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Colors.md3.on_surface_variant
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            Layout.bottomMargin: 2
            spacing: 6

            ActionButton {
                visible: card.isModified
                implicitHeight: 32
                radius: 16
                primary: true
                icon: "download-for-offline"
                label: Localization.t("presetsPage.update")
                tooltip: Localization.t("presetsPage.tooltip_overwrite")
                enabled: !ConfigPresetService.busy
                onClicked: card.overwriteRequested()
            }

            ActionButton {
                implicitHeight: 32
                radius: 16
                primary: !card.isCurrent
                icon: card.isExactActive ? "check" : ""
                label: card.isExactActive
                    ? Localization.t("presetsPage.applied")
                    : (card.isModified ? Localization.t("presetsPage.reapply") : Localization.t("presetsPage.apply"))
                enabled: card.canApply && !card.isExactActive
                onClicked: card.applyRequested()
            }

            Item { Layout.fillWidth: true }

            Row {
                spacing: 2

                CardIconButton {
                    iconName: "edit"
                    tooltipText: Localization.t("presetsPage.rename")
                    leftRadius: 16
                    rightRadius: 5
                    onActivated: card.renameStarted()
                }

                CardIconButton {
                    visible: !card.isModified
                    iconName: "download-for-offline"
                    tooltipText: Localization.t("presetsPage.tooltip_overwrite")
                    leftRadius: 5
                    rightRadius: 5
                    onActivated: card.overwriteRequested()
                }

                CardIconButton {
                    iconName: "copy"
                    tooltipText: Localization.t("presetsPage.duplicate")
                    leftRadius: 5
                    rightRadius: 5
                    onActivated: card.duplicateRequested()
                }

                Rectangle {
                    implicitHeight: 32
                    implicitWidth: card.isConfirmingDelete ? (deleteBtnRow.implicitWidth + 18) : 32
                    topLeftRadius: 5
                    bottomLeftRadius: 5
                    topRightRadius: 16
                    bottomRightRadius: 16
                    color: (card.isConfirmingDelete || delBtnMouse.containsMouse)
                        ? Colors.md3.error
                        : Qt.alpha(Colors.md3.error, 0.85)
                    opacity: ConfigPresetService.busy ? 0.38 : 1.0

                    Behavior on implicitWidth { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        id: deleteBtnRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "delete"
                            iconSize: 16
                            color: Colors.md3.on_error
                            transitionType: "none"
                        }

                        Text {
                            visible: card.isConfirmingDelete
                            anchors.verticalCenter: parent.verticalCenter
                            text: Localization.t("presetsPage.confirm_delete")
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Colors.md3.on_error
                        }
                    }

                    Tooltip {
                        text: card.isConfirmingDelete
                            ? Localization.t("presetsPage.confirm_delete")
                            : Localization.t("presetsPage.delete")
                    }

                    MouseArea {
                        id: delBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !ConfigPresetService.busy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.deleteRequested()
                    }
                }
            }
        }
    }
}
