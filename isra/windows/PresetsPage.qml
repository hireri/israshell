pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.style
import qs.services
import qs.components
import qs.windows.components
import qs.icons

PageBase {
    id: page

    pageId: "presets"
    title: Localization.t("presetsPage.title")
    subtitle: Localization.t("presetsPage.subtitle")

    property string renamingPath: ""
    property string renameDraft: ""
    property string confirmDeletePath: ""
    property string saveName: ""
    property bool saveIncludeWall: true

    property bool scopeLayout: true
    property bool scopeWallpaper: true
    property bool scopeTheme: true
    property bool scopePreferences: false

    Timer {
        id: deleteResetTimer
        interval: 4000
        onTriggered: page.confirmDeletePath = ""
    }

    function barModeLabel(mode) {
        const keys = [
            "presetsPage.bar_mode_hugging",
            "presetsPage.bar_mode_attached",
            "presetsPage.bar_mode_floating",
            "presetsPage.bar_mode_chromebook",
            "presetsPage.bar_mode_frame"
        ];
        return Localization.t(keys[Number(mode)] ?? keys[0]);
    }

    function dockEdgeLabel(edge) {
        const keys = [
            "presetsPage.edge_top",
            "presetsPage.edge_bottom",
            "presetsPage.edge_left",
            "presetsPage.edge_right"
        ];
        return Localization.t(keys[Number(edge)] ?? keys[1]);
    }

    component CardIconButton: Rectangle {
        id: iconBtn
        required property string iconName
        required property string tooltipText
        signal activated()

        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        radius: 16
        color: iconBtnMouse.containsMouse
            ? Config.dim(Colors.md3.surface_container_highest)
            : Qt.alpha(Config.dim(Colors.md3.surface_container_highest), 0)
        opacity: ConfigPresetService.busy ? 0.38 : 1.0
        Behavior on color { ColorAnimation { duration: 120 } }

        MaterialIcon {
            anchors.centerIn: parent
            name: iconBtn.iconName
            iconSize: 16
            color: iconBtnMouse.containsMouse ? Colors.md3.on_surface : Colors.md3.on_surface_variant
            transitionType: "none"
        }

        Tooltip { text: iconBtn.tooltipText }

        MouseArea {
            id: iconBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !ConfigPresetService.busy
            cursorShape: Qt.PointingHandCursor
            onClicked: iconBtn.activated()
        }
    }

    function summaryText(entry) {
        if (!entry || !entry.preview)
            return "";
        const p = entry.preview;
        const parts = [];
        parts.push(page.barModeLabel(p.bar?.mode ?? 0));
        if (p.dock?.enabled)
            parts.push(Localization.t("presetsPage.summary_dock").arg(page.dockEdgeLabel(p.dock?.edge ?? 1)));
        if (p.clock?.enabled)
            parts.push(p.clock?.layout === "analog"
                ? Localization.t("presetsPage.summary_clock_analog")
                : Localization.t("presetsPage.summary_clock_digital"));
        if ((p.widgetCount ?? 0) > 0)
            parts.push(Localization.t("presetsPage.summary_widgets").arg(p.widgetCount));
        return parts.join(" · ");
    }

    function canApplyEntry(entry) {
        if (!entry || ConfigPresetService.busy)
            return false;
        const wallOk = Boolean(entry.hasWallpaper && entry.wallExists);
        return page.scopeLayout
            || (page.scopeWallpaper && wallOk)
            || page.scopeTheme
            || page.scopePreferences;
    }

    function applyEntry(entry) {
        if (!entry)
            return;
        page.confirmDeletePath = "";
        ConfigPresetService.applyPreset(entry.path, {
            layout: page.scopeLayout,
            wallpaper: page.scopeWallpaper && Boolean(entry.hasWallpaper && entry.wallExists),
            theme: page.scopeTheme,
            preferences: page.scopePreferences
        });
    }

    function saveCurrentPreset() {
        if (ConfigPresetService.busy)
            return;
        ConfigPresetService.savePreset(page.saveName, page.saveIncludeWall && WallpaperService.currentWall !== "");
        page.saveName = "";
        saveNameField.clear();
    }

    function commitRename(entry) {
        if (!entry || page.renameDraft.trim() === "")
            return;
        ConfigPresetService.renamePreset(entry.path, page.renameDraft);
        page.renamingPath = "";
    }

    function requestDelete(entry) {
        if (!entry || ConfigPresetService.busy)
            return;
        if (page.confirmDeletePath === entry.path) {
            page.confirmDeletePath = "";
            deleteResetTimer.stop();
            if (page.renamingPath === entry.path)
                page.renamingPath = "";
            ConfigPresetService.deletePreset(entry.path);
        } else {
            page.confirmDeletePath = entry.path;
            deleteResetTimer.restart();
        }
    }

    SectionCard {
        Layout.fillWidth: true

        SectionBlock {
            padding: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextInputField {
                    id: saveNameField
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    monospace: false
                    text: page.saveName
                    placeholder: Localization.t("presetsPage.preset_name_placeholder")
                    onEdited: t => page.saveName = t
                    onAccepted: page.saveCurrentPreset()
                }

                Rectangle {
                    id: wallToggle
                    readonly property bool hasWall: WallpaperService.currentWall !== ""
                    readonly property bool active: page.saveIncludeWall && hasWall

                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    Layout.alignment: Qt.AlignVCenter
                    radius: 12
                    color: active
                        ? Colors.md3.primary_container
                        : (wallToggleMouse.containsMouse
                            ? Config.dim(Colors.md3.surface_container_highest)
                            : Config.dim(Colors.md3.surface_container_high))
                    opacity: hasWall ? 1.0 : 0.38

                    Behavior on color { ColorAnimation { duration: 120 } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        name: "image"
                        iconSize: 18
                        filled: wallToggle.active
                        color: wallToggle.active ? Colors.md3.on_primary_container : Colors.md3.on_surface_variant
                        transitionType: "circle"
                    }

                    Tooltip {
                        text: wallToggle.hasWall
                            ? Localization.t("presetsPage.tooltip_include_wallpaper")
                            : Localization.t("presetsPage.tooltip_no_active_wallpaper")
                    }

                    MouseArea {
                        id: wallToggleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: wallToggle.hasWall
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.saveIncludeWall = !page.saveIncludeWall
                    }
                }

                ActionButton {
                    Layout.alignment: Qt.AlignVCenter
                    primary: true
                    icon: "add"
                    label: ConfigPresetService.busy
                        ? Localization.t("presetsPage.saving")
                        : Localization.t("presetsPage.save_preset")
                    enabled: !ConfigPresetService.busy
                    onClicked: page.saveCurrentPreset()
                }
            }
        }

        SectionBlock {
            visible: ConfigPresetService.entries.length > 0
            padding: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: Localization.t("presetsPage.what_to_apply")
                    font.family: Config.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Colors.md3.on_surface_variant
                    Layout.alignment: Qt.AlignVCenter
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    FilterChip {
                        label: Localization.t("presetsPage.scope_layout")
                        tooltip: Localization.t("presetsPage.scope_layout_desc")
                        active: page.scopeLayout
                        onToggled: active => page.scopeLayout = active
                    }

                    FilterChip {
                        label: Localization.t("presetsPage.scope_wallpaper")
                        tooltip: Localization.t("presetsPage.scope_wallpaper_desc")
                        active: page.scopeWallpaper
                        onToggled: active => page.scopeWallpaper = active
                    }

                    FilterChip {
                        label: Localization.t("presetsPage.scope_theme")
                        tooltip: Localization.t("presetsPage.scope_theme_desc")
                        active: page.scopeTheme
                        onToggled: active => page.scopeTheme = active
                    }

                    FilterChip {
                        label: Localization.t("presetsPage.scope_preferences")
                        tooltip: Localization.t("presetsPage.scope_preferences_desc")
                        active: page.scopePreferences
                        onToggled: active => page.scopePreferences = active
                    }
                }
            }
        }
    }

    Rectangle {
        visible: ConfigPresetService.statusMessage !== ""
        Layout.fillWidth: true
        implicitHeight: statusRow.implicitHeight + 16
        radius: 14
        color: ConfigPresetService.statusIsError
            ? Colors.md3.error_container
            : Config.dim(Colors.md3.surface_container_high)

        RowLayout {
            id: statusRow
            anchors {
                fill: parent
                leftMargin: 14
                rightMargin: 14
            }
            spacing: 8

            MaterialIcon {
                name: ConfigPresetService.statusIsError ? "error" : "check-circle"
                iconSize: 16
                color: ConfigPresetService.statusIsError ? Colors.md3.on_error_container : Colors.md3.primary
                transitionType: "none"
            }

            Text {
                Layout.fillWidth: true
                text: ConfigPresetService.statusMessage
                font.family: Config.fontFamily
                font.pixelSize: 12
                color: ConfigPresetService.statusIsError ? Colors.md3.on_error_container : Colors.md3.on_surface
                wrapMode: Text.WordWrap
            }
        }
    }

    Rectangle {
        visible: ConfigPresetService.canRevert
        Layout.fillWidth: true
        implicitHeight: revertRow.implicitHeight + 14
        radius: 14
        color: Colors.md3.secondary_container

        RowLayout {
            id: revertRow
            anchors {
                fill: parent
                leftMargin: 14
                rightMargin: 10
            }
            spacing: 10

            MaterialIcon {
                name: "check-circle"
                iconSize: 16
                filled: true
                color: Colors.md3.on_secondary_container
                transitionType: "none"
            }

            Text {
                Layout.fillWidth: true
                text: Localization.t("presetsPage.applied_banner").arg(ConfigPresetService.lastAppliedBackup?.presetName ?? "")
                font.family: Config.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Colors.md3.on_secondary_container
                elide: Text.ElideRight
            }

            ActionButton {
                icon: "undo"
                label: Localization.t("presetsPage.revert_last")
                tooltip: Localization.t("presetsPage.tooltip_revert")
                onClicked: ConfigPresetService.revertLastApply()
            }

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 14
                color: dismissRevertMouse.containsMouse
                    ? Qt.alpha(Colors.md3.on_secondary_container, 0.14)
                    : Qt.alpha(Colors.md3.on_secondary_container, 0)
                Behavior on color { ColorAnimation { duration: 120 } }

                MaterialIcon {
                    anchors.centerIn: parent
                    name: "close"
                    iconSize: 16
                    color: Colors.md3.on_secondary_container
                    transitionType: "none"
                }

                MouseArea {
                    id: dismissRevertMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ConfigPresetService.dismissRevert()
                }
            }
        }
    }

    Rectangle {
        visible: ConfigPresetService.entries.length === 0
        Layout.fillWidth: true
        implicitHeight: emptyCol.implicitHeight + 56
        radius: 18
        color: Config.dim(Colors.md3.surface_container)

        ColumnLayout {
            id: emptyCol
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 340)
            spacing: 8

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: 24
                color: Config.dim(Colors.md3.surface_container_high)

                MaterialIcon {
                    anchors.centerIn: parent
                    name: "palette"
                    iconSize: 24
                    color: Colors.md3.primary
                    transitionType: "none"
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Localization.t("presetsPage.empty_title")
                font.family: Config.fontFamily
                font.pixelSize: 14
                font.weight: Font.Medium
                color: Colors.md3.on_surface
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Localization.t("presetsPage.empty_subtitle")
                font.family: Config.fontFamily
                font.pixelSize: 12
                color: Colors.md3.outline
                wrapMode: Text.WordWrap
            }
        }
    }

    GridLayout {
        id: presetsGrid
        visible: ConfigPresetService.entries.length > 0
        Layout.fillWidth: true
        columns: width >= 540 ? 2 : 1
        columnSpacing: 14
        rowSpacing: 14

        Repeater {
            model: ConfigPresetService.entries

            delegate: Rectangle {
                id: presetCard
                required property var modelData
                readonly property bool isCurrent: ConfigPresetService.activePresetPath !== "" && ConfigPresetService.activePresetPath === modelData.path
                readonly property bool isModified: isCurrent && ConfigPresetService.activeModified
                readonly property bool isExactActive: isCurrent && !isModified
                readonly property bool isRenaming: page.renamingPath === modelData.path
                readonly property bool isConfirmingDelete: page.confirmDeletePath === modelData.path
                readonly property bool canApply: page.canApplyEntry(modelData)

                readonly property color accentColor: isModified ? Colors.md3.tertiary : Colors.md3.primary

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: cardCol.implicitHeight + 20
                radius: 18
                color: isCurrent
                    ? Qt.tint(Config.dim(Colors.md3.surface_container), Qt.alpha(accentColor, 0.08))
                    : Config.dim(Colors.md3.surface_container)
                border.width: (isCurrent || isRenaming) ? 1.5 : 0
                border.color: isRenaming ? Colors.md3.primary : accentColor

                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                ColumnLayout {
                    id: cardCol
                    anchors {
                        fill: parent
                        margins: 10
                    }
                    spacing: 10

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(114, Math.round(width * 9 / 16))

                        PresetPreview {
                            anchors.fill: parent
                            preview: presetCard.modelData.preview
                            radius: 12
                        }

                        Row {
                            anchors {
                                top: parent.top
                                left: parent.left
                                topMargin: presetCard.modelData.preview?.bar?.position === 0 ? 22 : 8
                                leftMargin: 8
                            }
                            spacing: 4

                            Rectangle {
                                visible: presetCard.isCurrent
                                height: 22
                                width: stateBadgeRow.implicitWidth + 14
                                radius: 11
                                color: presetCard.isModified ? Colors.md3.tertiary_container : Colors.md3.primary

                                Row {
                                    id: stateBadgeRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    MaterialIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: presetCard.isModified ? "edit" : "check"
                                        iconSize: 12
                                        color: presetCard.isModified ? Colors.md3.on_tertiary_container : Colors.md3.on_primary
                                        transitionType: "none"
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: presetCard.isModified
                                            ? Localization.t("presetsPage.modified")
                                            : Localization.t("presetsPage.active")
                                        font.family: Config.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        color: presetCard.isModified ? Colors.md3.on_tertiary_container : Colors.md3.on_primary
                                    }
                                }
                            }

                            Rectangle {
                                visible: presetCard.modelData.isLegacy
                                height: 22
                                width: legacyTagTxt.implicitWidth + 12
                                radius: 11
                                color: Qt.alpha(Colors.md3.surface_container, 0.9)

                                Text {
                                    id: legacyTagTxt
                                    anchors.centerIn: parent
                                    text: Localization.t("presetsPage.tag_legacy")
                                    font.family: Config.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    color: Colors.md3.on_surface_variant
                                }
                            }

                            Rectangle {
                                visible: presetCard.modelData.hasWallpaper && !presetCard.modelData.wallExists
                                height: 22
                                width: missingWallRow.implicitWidth + 12
                                radius: 11
                                color: Colors.md3.error_container

                                Row {
                                    id: missingWallRow
                                    anchors.centerIn: parent
                                    spacing: 3

                                    MaterialIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "error"
                                        iconSize: 12
                                        color: Colors.md3.on_error_container
                                        transitionType: "none"
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Localization.t("presetsPage.tag_missing_wallpaper")
                                        font.family: Config.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        color: Colors.md3.on_error_container
                                    }
                                }

                                Tooltip {
                                    text: Localization.t("presetsPage.tooltip_missing_wallpaper")
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        spacing: 2

                        RowLayout {
                            visible: !presetCard.isRenaming
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: presetCard.modelData.name
                                font.family: Config.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Colors.md3.on_surface
                                elide: Text.ElideRight
                            }

                            Text {
                                text: ConfigPresetService.relativeTime(presetCard.modelData.mtime, ConfigPresetService.nowTick)
                                font.family: Config.fontFamily
                                font.pixelSize: 11
                                color: Colors.md3.outline
                            }
                        }

                        RowLayout {
                            visible: presetCard.isRenaming
                            Layout.fillWidth: true
                            spacing: 6

                            TextInputField {
                                id: inlineRenameField
                                Layout.fillWidth: true
                                implicitHeight: 32
                                fontSize: 12
                                monospace: false
                                text: presetCard.isRenaming ? page.renameDraft : ""
                                placeholder: Localization.t("presetsPage.rename_placeholder")
                                onEdited: t => {
                                    if (presetCard.isRenaming)
                                        page.renameDraft = t;
                                }
                                onAccepted: page.commitRename(presetCard.modelData)
                                onEscaped: page.renamingPath = ""
                            }

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 16
                                color: Colors.md3.primary
                                opacity: page.renameDraft.trim() !== "" && !ConfigPresetService.busy ? 1.0 : 0.38

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    name: "check"
                                    iconSize: 16
                                    color: Colors.md3.on_primary
                                    transitionType: "none"
                                }

                                Tooltip { text: Localization.t("presetsPage.save_name") }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: page.renameDraft.trim() !== "" && !ConfigPresetService.busy
                                    onClicked: page.commitRename(presetCard.modelData)
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 16
                                color: cancelRenameMouse.containsMouse
                                    ? Config.dim(Colors.md3.surface_container_highest)
                                    : Qt.alpha(Config.dim(Colors.md3.surface_container_highest), 0)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    iconSize: 16
                                    color: Colors.md3.on_surface_variant
                                    transitionType: "none"
                                }

                                Tooltip { text: Localization.t("presetsPage.cancel_rename") }

                                MouseArea {
                                    id: cancelRenameMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.renamingPath = ""
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: page.summaryText(presetCard.modelData)
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            color: Colors.md3.on_surface_variant
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 2
                        Layout.rightMargin: 2
                        Layout.bottomMargin: 2
                        spacing: 6

                        Rectangle {
                            id: applyBtn
                            implicitHeight: 32
                            implicitWidth: applyRow.implicitWidth + 22
                            radius: 16
                            color: presetCard.isExactActive
                                ? (applyMouse.containsMouse ? Config.dim(Colors.md3.surface_container_highest) : Colors.md3.secondary_container)
                                : (applyMouse.containsMouse ? Qt.lighter(Colors.md3.primary, 1.06) : Colors.md3.primary)
                            opacity: presetCard.canApply ? 1.0 : 0.38

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: applyRow
                                anchors.centerIn: parent
                                spacing: 6
                                scale: applyMouse.pressed ? 0.94 : 1.0
                                Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                                MaterialIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"
                                    iconSize: 16
                                    color: presetCard.isExactActive ? Colors.md3.on_secondary_container : Colors.md3.on_primary
                                    transitionType: "none"
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: presetCard.isExactActive
                                        ? Localization.t("presetsPage.applied")
                                        : (presetCard.isModified
                                            ? Localization.t("presetsPage.reapply")
                                            : Localization.t("presetsPage.apply"))
                                    font.family: Config.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: presetCard.isExactActive ? Colors.md3.on_secondary_container : Colors.md3.on_primary
                                    renderType: Text.NativeRendering
                                }
                            }

                            MouseArea {
                                id: applyMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: presetCard.canApply
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.applyEntry(presetCard.modelData)
                            }
                        }

                        Rectangle {
                            visible: presetCard.isModified
                            implicitHeight: 32
                            implicitWidth: updatePillRow.implicitWidth + 18
                            radius: 16
                            color: updatePillMouse.containsMouse
                                ? Qt.lighter(Colors.md3.tertiary_container, 1.06)
                                : Colors.md3.tertiary_container
                            opacity: ConfigPresetService.busy ? 0.38 : 1.0
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: updatePillRow
                                anchors.centerIn: parent
                                spacing: 5

                                MaterialIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "download-for-offline"
                                    iconSize: 15
                                    color: Colors.md3.on_tertiary_container
                                    transitionType: "none"
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Localization.t("presetsPage.update")
                                    font.family: Config.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Colors.md3.on_tertiary_container
                                    renderType: Text.NativeRendering
                                }
                            }

                            Tooltip { text: Localization.t("presetsPage.tooltip_overwrite") }

                            MouseArea {
                                id: updatePillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !ConfigPresetService.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    page.confirmDeletePath = "";
                                    ConfigPresetService.overwritePreset(presetCard.modelData.path, presetCard.modelData.name);
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                        }

                        CardIconButton {
                            iconName: "edit"
                            tooltipText: Localization.t("presetsPage.rename")
                            onActivated: {
                                page.confirmDeletePath = "";
                                page.renameDraft = presetCard.modelData.name;
                                page.renamingPath = presetCard.modelData.path;
                                Qt.callLater(() => inlineRenameField.focusField());
                            }
                        }

                        CardIconButton {
                            visible: !presetCard.isModified
                            iconName: "download-for-offline"
                            tooltipText: Localization.t("presetsPage.tooltip_overwrite")
                            onActivated: {
                                page.confirmDeletePath = "";
                                ConfigPresetService.overwritePreset(presetCard.modelData.path, presetCard.modelData.name);
                            }
                        }

                        CardIconButton {
                            iconName: "copy"
                            tooltipText: Localization.t("presetsPage.duplicate")
                            onActivated: {
                                page.confirmDeletePath = "";
                                ConfigPresetService.duplicatePreset(presetCard.modelData.path);
                            }
                        }

                        Rectangle {
                            implicitHeight: 32
                            implicitWidth: presetCard.isConfirmingDelete ? (deleteBtnRow.implicitWidth + 18) : 32
                            radius: 16
                            color: presetCard.isConfirmingDelete
                                ? Colors.md3.error_container
                                : (delBtnMouse.containsMouse
                                    ? Qt.alpha(Colors.md3.error_container, 0.7)
                                    : Qt.alpha(Colors.md3.error_container, 0))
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
                                    color: (presetCard.isConfirmingDelete || delBtnMouse.containsMouse)
                                        ? Colors.md3.on_error_container
                                        : Colors.md3.on_surface_variant
                                    transitionType: "none"
                                }

                                Text {
                                    visible: presetCard.isConfirmingDelete
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Localization.t("presetsPage.confirm_delete")
                                    font.family: Config.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Colors.md3.on_error_container
                                }
                            }

                            Tooltip {
                                text: presetCard.isConfirmingDelete
                                    ? Localization.t("presetsPage.confirm_delete")
                                    : Localization.t("presetsPage.delete")
                            }

                            MouseArea {
                                id: delBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !ConfigPresetService.busy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.requestDelete(presetCard.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
