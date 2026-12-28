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
    property string confirmDeletePath: ""
    property string saveName: ""
    property bool saveIncludeWall: true
    property bool saveOpen: false

    property bool scopeLayout: true
    property bool scopeWallpaper: true
    property bool scopeTheme: true
    property bool scopePreferences: false

    readonly property var _barModeKeys: [
        "presetsPage.bar_mode_hugging",
        "presetsPage.bar_mode_attached",
        "presetsPage.bar_mode_floating",
        "presetsPage.bar_mode_chromebook",
        "presetsPage.bar_mode_frame"
    ]
    readonly property var _dockEdgeKeys: [
        "presetsPage.edge_top",
        "presetsPage.edge_bottom",
        "presetsPage.edge_left",
        "presetsPage.edge_right"
    ]

    Timer {
        id: deleteResetTimer
        interval: 4000
        onTriggered: page.confirmDeletePath = ""
    }

    function summaryTags(entry) {
        if (!entry || !entry.preview)
            return [];
        const p = entry.preview;
        const parts = [Localization.t(_barModeKeys[Number(p.bar?.mode ?? 0)] ?? _barModeKeys[0])];
        if (p.dock?.enabled)
            parts.push(Localization.t("presetsPage.summary_dock").arg(Localization.t(_dockEdgeKeys[Number(p.dock?.edge ?? 1)] ?? _dockEdgeKeys[1])));
        if (p.clock?.enabled)
            parts.push(p.clock?.layout === "analog"
                ? Localization.t("presetsPage.summary_clock_analog")
                : Localization.t("presetsPage.summary_clock_digital"));
        if ((p.widgetCount ?? 0) > 0)
            parts.push(Localization.t("presetsPage.summary_widgets").arg(p.widgetCount));
        return parts;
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

    function openSaveComposer() {
        page.saveOpen = true;
        Qt.callLater(() => saveNameField.focusField());
    }

    function closeSaveComposer() {
        page.saveOpen = false;
        page.saveName = "";
        saveNameField.clear();
    }

    function saveCurrentPreset() {
        if (ConfigPresetService.busy)
            return;
        ConfigPresetService.savePreset(page.saveName, page.saveIncludeWall && WallpaperService.currentWall !== "");
        page.closeSaveComposer();
    }

    Column {
        Layout.fillWidth: true
        spacing: 0

        RowLayout {
            visible: ConfigPresetService.entries.length > 0
            width: parent.width
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: Localization.t("presetsPage.what_to_apply")
                    font.family: Config.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Colors.md3.outline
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

            ActionButton {
                Layout.alignment: Qt.AlignVCenter
                primary: !page.saveOpen
                icon: page.saveOpen ? "close" : "add"
                label: ConfigPresetService.busy
                    ? Localization.t("presetsPage.saving")
                    : (page.saveOpen ? Localization.t("presetsPage.cancel_rename") : Localization.t("presetsPage.save_preset"))
                enabled: !ConfigPresetService.busy
                onClicked: page.saveOpen ? page.closeSaveComposer() : page.openSaveComposer()
            }
        }

        Item {
            id: saveDrawerWrap
            readonly property real topGap: ConfigPresetService.entries.length > 0 ? 12 : 0
            width: parent.width
            height: page.saveOpen ? (saveDrawer.implicitHeight + topGap) : 0
            visible: height > 0
            clip: true
            opacity: page.saveOpen ? 1 : 0

            Behavior on height {
                NumberAnimation {
                    duration: 350
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: 350
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                }
            }

            Rectangle {
                id: saveDrawer
                y: saveDrawerWrap.topGap
                width: parent.width
                implicitHeight: saveDrawerCol.implicitHeight
                radius: 18
                color: Config.dim(Colors.md3.surface_container)

                Column {
                    id: saveDrawerCol
                    width: parent.width

                    Item {
                        width: parent.width
                        height: 52

                        Text {
                            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                            text: Localization.t("presetsPage.rename_placeholder")
                            font.family: Config.fontFamily
                            font.pixelSize: 13
                            color: Colors.md3.on_surface
                        }

                        TextInputField {
                            id: saveNameField
                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            implicitWidth: Math.min(300, Math.max(180, parent.width * 0.48))
                            monospace: false
                            text: page.saveName
                            placeholder: Localization.t("presetsPage.preset_name_placeholder")
                            onEdited: t => page.saveName = t
                            onAccepted: page.saveCurrentPreset()
                            onEscaped: page.closeSaveComposer()
                        }

                        Rectangle {
                            anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 18; rightMargin: 18 }
                            height: 1
                            color: Colors.md3.outline_variant
                            opacity: 0.5
                        }
                    }

                    Item {
                        width: parent.width
                        height: 54

                        Row {
                            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                            spacing: 10
                            opacity: WallpaperService.currentWall !== "" ? 1.0 : 0.45

                            Md3Switch {
                                anchors.verticalCenter: parent.verticalCenter
                                checked: page.saveIncludeWall && WallpaperService.currentWall !== ""
                                enabled: WallpaperService.currentWall !== ""
                                onToggled: v => page.saveIncludeWall = v
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: WallpaperService.currentWall !== ""
                                    ? Localization.t("presetsPage.include_wallpaper")
                                    : Localization.t("presetsPage.tooltip_no_active_wallpaper")
                                font.family: Config.fontFamily
                                font.pixelSize: 13
                                color: Colors.md3.on_surface_variant
                            }
                        }

                        ActionButton {
                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            primary: true
                            icon: "check"
                            label: ConfigPresetService.busy
                                ? Localization.t("presetsPage.saving")
                                : Localization.t("presetsPage.save_preset")
                            enabled: !ConfigPresetService.busy
                            onClicked: page.saveCurrentPreset()
                        }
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
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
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
            anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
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
        implicitHeight: emptyCol.implicitHeight + 72
        radius: 20
        color: Config.dim(Colors.md3.surface_container)

        ColumnLayout {
            id: emptyCol
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 340)
            spacing: 10

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 52
                Layout.preferredHeight: 52
                radius: 26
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
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: Colors.md3.on_surface
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Localization.t("presetsPage.empty_subtitle")
                font.family: Config.fontFamily
                font.pixelSize: 12
                color: Colors.md3.on_surface_variant
                wrapMode: Text.WordWrap
            }

            ActionButton {
                visible: !page.saveOpen
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                primary: true
                icon: "add"
                label: Localization.t("presetsPage.save_preset")
                enabled: !ConfigPresetService.busy
                onClicked: page.openSaveComposer()
            }
        }
    }

    GridLayout {
        id: presetsGrid
        visible: ConfigPresetService.entries.length > 0
        Layout.fillWidth: true
        columns: width >= 540 ? 2 : 1
        columnSpacing: 16
        rowSpacing: 16

        Repeater {
            model: ConfigPresetService.entries

            delegate: PresetCard {
                id: presetCard
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredWidth: 1

                entry: modelData
                tags: page.summaryTags(modelData)
                isRenaming: page.renamingPath === modelData.path
                isConfirmingDelete: page.confirmDeletePath === modelData.path
                canApply: page.canApplyEntry(modelData)

                onApplyRequested: page.applyEntry(modelData)
                onOverwriteRequested: {
                    page.confirmDeletePath = "";
                    ConfigPresetService.overwritePreset(modelData.path, modelData.name);
                }
                onDuplicateRequested: {
                    page.confirmDeletePath = "";
                    ConfigPresetService.duplicatePreset(modelData.path);
                }
                onDeleteRequested: page.requestDelete(modelData)
                onRenameStarted: {
                    page.confirmDeletePath = "";
                    page.renamingPath = modelData.path;
                }
                onRenameCommitted: newName => {
                    ConfigPresetService.renamePreset(modelData.path, newName);
                    page.renamingPath = "";
                }
                onRenameCancelled: page.renamingPath = ""
            }
        }
    }
}
