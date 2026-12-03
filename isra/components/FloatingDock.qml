pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

import qs.style
import qs.services

Item {
    id: dockRoot

    required property var modelData

    component DockSection: Loader {
        visible: active
        Layout.alignment: Qt.AlignCenter
    }

    component DockSeparator: Item {
        implicitWidth: dockRoot.isVerticalEdge ? dockRoot.itemCellSize : 1
        implicitHeight: dockRoot.isVerticalEdge ? 1 : dockRoot.itemCellSize

        Rectangle {
            anchors.centerIn: parent
            width: dockRoot.isVerticalEdge ? dockRoot.itemCellSize * 0.6 : 1
            height: dockRoot.isVerticalEdge ? 1 : dockRoot.itemCellSize * 0.6
            radius: 0.5
            color: Qt.alpha(Colors.md3.outline_variant, 0.6)
        }
    }

    readonly property int configEdge: Config.floatingDock.edge
    property int activeEdge: 1
    property bool edgeSwapping: false

    Component.onCompleted: activeEdge = Config.floatingDock.edge

    onConfigEdgeChanged: {
        if (configEdge === activeEdge)
            return;
        edgeSwapping = true;
        edgeSwapTimer.restart();
    }

    Timer {
        id: edgeSwapTimer
        interval: 260
        onTriggered: {
            dockRoot.activeEdge = dockRoot.configEdge;
            dockRoot.edgeSwapping = false;
        }
    }

    readonly property int edge: activeEdge
    readonly property bool isVerticalEdge: edge === 2 || edge === 3
    readonly property int orientation: isVerticalEdge ? 1 : 0

    readonly property int itemGlyphSize: Config.floatingDock.iconSize
    readonly property int itemCellSize: itemGlyphSize + 12
    readonly property int itemSpacing: 8
    readonly property int pillPadding: 6
    readonly property int pillThickness: itemCellSize + pillPadding * 2
    
    readonly property var win: dockRoot.QsWindow.window
    readonly property bool melt: win?.dockMeltActive ?? false
    readonly property real frameInset: melt ? Math.max(0, win?.farInset ?? 0) : (win?.frameInset ?? 0)
    readonly property int edgeMargin: 8
    readonly property real restMargin: melt ? frameInset : edgeMargin + frameInset
    readonly property int sensorThickness: 6

    readonly property bool pinned: Config.floatingDock.exclusiveZone
    readonly property bool smartHide: Config.floatingDock.smartHide

    readonly property int hideMargin: 24
    readonly property bool hasWindowsUnderneath: {
        const s = dockRoot.modelData;
        if (!s)
            return false;
        const m = dockRoot.hideMargin;
        const x = s.x + pill.restX - m, y = s.y + pill.restY - m;
        const w = pill.width + m * 2, h = pill.height + m * 2;
        return CompositorService.clientRects.some(r =>
            r.x < x + w && r.x + r.w > x && r.y < y + h && r.y + r.h > y);
    }

    readonly property bool hovered: sensorHover.hovered || pillHover.hovered
    property bool hoverLatched: false

    property bool fileDragOverSensor: false

    onHoveredChanged: {
        if (hovered) {
            hideDelay.stop();
            hoverLatched = true;
        } else {
            hideDelay.restart();
        }
    }

    Timer {
        id: hideDelay
        interval: 400
        onTriggered: dockRoot.hoverLatched = false
    }

    readonly property bool interactionHold: dockModelImpl.draggingKey !== "" || hoverPopup.isOpen || hoverPopup.menuOpen || trashBusy
        || fileDragOverSensor || trashFileHovering
    property bool trashBusy: false
    property bool trashFileHovering: false

    readonly property bool forceHidden: EditModeService.active || AiAssistantService.visible
        || LockscreenService.lockAnimating || LockscreenService.locked

    readonly property bool revealed: !forceHidden
        && (pinned || hoverLatched || interactionHold || (smartHide && !hasWindowsUnderneath))

    DockModel {
        id: dockModelImpl
        orientation: dockRoot.orientation
        itemStride: dockRoot.itemCellSize + dockRoot.itemSpacing
    }
    readonly property DockModel dockModel: dockModelImpl
    readonly property var pinnedApps: dockModelImpl.pinnedApps
    function togglePinned(appId: string): void { dockModelImpl.togglePinned(appId); }
    function getDesktopEntry(appId: string): var { return dockModelImpl.getDesktopEntry(appId); }
    readonly property string draggingKey: dockModelImpl.draggingKey
    readonly property real dragPos: dockModelImpl.dragPos
    readonly property real dragClickOffset: dockModelImpl.dragClickOffset
    readonly property var displayModel: dockModelImpl.displayModel

    function beginDrag(key: string, pos: real): void { dockModelImpl.beginDrag(key, pos); }
    function updateDrag(key: string, pos: real): void { dockModelImpl.updateDrag(key, pos); }
    function endDrag(): void { dockModelImpl.endDrag(); }

    readonly property Item rowContainer: itemsView.contentItem

    onDisplayModelChanged: hoverPopup.syncWithModel()

    readonly property bool hasContent: Config.floatingDock.showLauncher
        || Config.floatingDock.showTrash
        || Config.floatingDock.showMusicPlayer
        || dockModelImpl.viewModel.count > 0

    visible: hasContent
    anchors.fill: parent

    readonly property alias pillItem: pill
    readonly property alias sensorStripItem: sensorStrip

    Item {
        id: contentRoot
        anchors.fill: parent

        Item {
            id: sensorStrip

            HoverHandler {
                id: sensorHover
            }

            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]
                onEntered: dockRoot.fileDragOverSensor = true
                onExited: dockRoot.fileDragOverSensor = false
                onDropped: dockRoot.fileDragOverSensor = false
            }

            width: dockRoot.isVerticalEdge ? dockRoot.sensorThickness : pill.width
            height: dockRoot.isVerticalEdge ? pill.height : dockRoot.sensorThickness

            x: {
                if (!dockRoot.isVerticalEdge) return (parent.width - width) / 2;
                return dockRoot.edge === 2 ? 0 : parent.width - width;
            }
            y: {
                if (dockRoot.isVerticalEdge) return (parent.height - height) / 2;
                return dockRoot.edge === 0 ? 0 : parent.height - height;
            }
        }

        Rectangle {
            id: pill

            implicitWidth: dockRoot.isVerticalEdge ? dockRoot.pillThickness : contentLayout.implicitWidth + dockRoot.pillPadding * 2
            implicitHeight: dockRoot.isVerticalEdge ? contentLayout.implicitHeight + dockRoot.pillPadding * 2 : dockRoot.pillThickness
            width: implicitWidth
            height: implicitHeight
            radius: Math.min(width, height) / 2

            clip: true

            readonly property int slideSign: (dockRoot.edge === 0 || dockRoot.edge === 2) ? -1 : 1
            readonly property real hiddenOffset: dockRoot.pillThickness + dockRoot.edgeMargin * 2

            readonly property real restX: {
                if (!dockRoot.isVerticalEdge) return (parent.width - width) / 2;
                return dockRoot.edge === 2 ? dockRoot.restMargin : (parent.width - width - dockRoot.restMargin);
            }
            readonly property real restY: {
                if (dockRoot.isVerticalEdge) return (parent.height - height) / 2;
                return dockRoot.edge === 0 ? dockRoot.restMargin : (parent.height - height - dockRoot.restMargin);
            }

            property real slideProgress: (dockRoot.revealed && !dockRoot.edgeSwapping) ? 0 : 1
            Behavior on slideProgress {
                NumberAnimation {
                    duration: 260
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.4, 0, 0.2, 1, 1, 1]
                }
            }

            readonly property real slideOffset: slideSign * hiddenOffset * slideProgress

            x: restX + (dockRoot.isVerticalEdge ? slideOffset : 0)
            y: restY + (dockRoot.isVerticalEdge ? 0 : slideOffset)

            color: dockRoot.melt ? "transparent" : Config.dim(Colors.md3.surface_container)
            border.width: dockRoot.melt ? 0 : 1
            border.color: Qt.alpha(Colors.md3.outline, 0.18)

            readonly property real meltDepth: {
                const w = dockRoot.win;
                if (!w) return 0;
                const t = dockRoot.frameInset > 0 ? dockRoot.frameInset : -1;
                switch (dockRoot.edge) {
                case 0: return y + height - t;
                case 1: return w.height - t - y;
                case 2: return x + width - t;
                default: return w.width - t - x;
                }
            }

            MeltReporter {
                win: dockRoot.win
                key: "floatingDock"
                rect: Qt.rect(pill.x, pill.y, pill.width, pill.height)
                edge: dockRoot.edge
                depth: pill.meltDepth
                active: dockRoot.melt && dockRoot.hasContent && pill.meltDepth > 0.5
            }

            HoverHandler {
                id: pillHover
            }

            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]
                onEntered: dockRoot.fileDragOverSensor = true
                onExited: dockRoot.fileDragOverSensor = false
                onDropped: dockRoot.fileDragOverSensor = false
            }

            readonly property Item rowContainer: dockRoot.rowContainer
            readonly property int orientation: dockRoot.orientation
            readonly property string draggingKey: dockRoot.draggingKey
            readonly property real dragPos: dockRoot.dragPos
            readonly property real dragClickOffset: dockRoot.dragClickOffset
            readonly property var pinnedApps: dockRoot.pinnedApps
            readonly property var displayModel: dockRoot.displayModel
            readonly property DockModel dockModel: dockRoot.dockModel
            readonly property int itemGlyphSize: dockRoot.itemGlyphSize
            readonly property int itemCellSize: dockRoot.itemCellSize
            function togglePinned(appId: string): void { dockRoot.togglePinned(appId); }
            function getDesktopEntry(appId: string): var { return dockRoot.getDesktopEntry(appId); }
            function beginDrag(key: string, pos: real): void { dockRoot.beginDrag(key, pos); }
            function updateDrag(key: string, pos: real): void { dockRoot.updateDrag(key, pos); }
            function endDrag(): void { dockRoot.endDrag(); }
            function updateDragPoint(p: point): void { dockRoot.updateDragPoint(p); }

            GridLayout {
                id: contentLayout
                anchors.centerIn: parent
                columns: dockRoot.isVerticalEdge ? 1 : -1
                rows: dockRoot.isVerticalEdge ? -1 : 1
                columnSpacing: dockRoot.itemSpacing
                rowSpacing: dockRoot.itemSpacing

                DockSection {
                    active: Config.floatingDock.showLauncher
                    sourceComponent: LauncherButton {
                        cellSize: dockRoot.itemCellSize
                        glyphSize: dockRoot.itemGlyphSize
                        showBackground: false
                    }
                }

                Item {
                    Layout.alignment: Qt.AlignCenter
                    visible: dockModelImpl.viewModel.count > 0

                    implicitWidth: dockRoot.isVerticalEdge
                        ? dockRoot.itemCellSize
                        : Math.max(0, itemsView.contentWidth - dockRoot.itemSpacing)
                    implicitHeight: dockRoot.isVerticalEdge
                        ? Math.max(0, itemsView.contentHeight - dockRoot.itemSpacing)
                        : dockRoot.itemCellSize

                    ListView {
                        id: itemsView
                        x: dockRoot.isVerticalEdge ? 0 : -dockRoot.itemSpacing / 2
                        y: dockRoot.isVerticalEdge ? -dockRoot.itemSpacing / 2 : 0
                        width: dockRoot.isVerticalEdge ? dockRoot.itemCellSize : contentWidth
                        height: dockRoot.isVerticalEdge ? contentHeight : dockRoot.itemCellSize
                        orientation: dockRoot.isVerticalEdge ? ListView.Vertical : ListView.Horizontal
                        interactive: false
                        spacing: 0
                        clip: false
                        model: dockModelImpl.viewModel

                        readonly property Transition slideTransition: Transition {
                            NumberAnimation { properties: "x,y"; duration: 220; easing.type: Easing.OutCubic }
                        }

                        move: dockRoot.draggingKey === "" ? slideTransition : null
                        moveDisplaced: slideTransition

                        delegate: Item {
                            id: delegateRoot
                            required property string _key
                            required property bool _exiting
                            required property bool _instant

                            readonly property var livePayload: {
                                let items = dockRoot.displayModel;
                                if (!items) return null;
                                for (let i = 0; i < items.length; i++) {
                                    if (items[i] && items[i].key === _key) return items[i];
                                }
                                return null;
                            }

                            property var payload: null
                            onLivePayloadChanged: if (livePayload) payload = livePayload

                            readonly property bool isSeparator: delegateRoot.payload ? !!delegateRoot.payload.isSeparator : false

                            readonly property int fullExtent: (isSeparator ? 1 : dockRoot.itemCellSize)
                                + dockRoot.itemSpacing

                            readonly property real targetExtent: _exiting ? 0 : fullExtent
                            property real extent: 0

                            property bool suppressInitialAnim: _instant
                            property bool suppressSizeAnim: false
                            Behavior on extent {
                                enabled: !delegateRoot.suppressInitialAnim && !delegateRoot.suppressSizeAnim
                                NumberAnimation {
                                    duration: dockModelImpl.exitDuration
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: [0.4, 0, 0.2, 1, 1, 1]
                                }
                            }
                            function applyExtent(): void { extent = targetExtent; }
                            onTargetExtentChanged: Qt.callLater(applyExtent)
                            Component.onCompleted: {
                                if (livePayload) payload = livePayload;
                                if (_instant) {
                                    extent = targetExtent;
                                    Qt.callLater(() => suppressInitialAnim = false);
                                } else {
                                    Qt.callLater(applyExtent);
                                }
                            }

                            Connections {
                                target: dockRoot
                                function onItemCellSizeChanged() {
                                    delegateRoot.suppressSizeAnim = true;
                                    delegateRoot.extent = delegateRoot.targetExtent;
                                    Qt.callLater(() => delegateRoot.suppressSizeAnim = false);
                                }
                            }

                            width: dockRoot.isVerticalEdge ? dockRoot.itemCellSize : extent
                            height: dockRoot.isVerticalEdge ? extent : dockRoot.itemCellSize

                            z: dockRoot.draggingKey === delegateRoot.itemKey ? 100 : 0

                            readonly property real targetOffset: {
                                if (dockRoot.draggingKey === "") return 0;
                                if (dockRoot.draggingKey === delegateRoot.itemKey) {
                                    const stride = dockModelImpl.itemStride;
                                    const _rev = dockModelImpl.viewModelRevision;
                                    const layoutIndex = dockModelImpl.layoutIndexOf(delegateRoot.itemKey);
                                    let clampedPos = Math.max(0, Math.min((dockRoot.pinnedApps.length - 1) * stride, dockRoot.dragPos - dockRoot.dragClickOffset));
                                    return clampedPos - (layoutIndex * stride);
                                }
                                return 0;
                            }

                            property real visualOffset: targetOffset

                            Behavior on visualOffset {
                                enabled: dockModelImpl.isReleasing || (dockRoot.draggingKey !== delegateRoot.itemKey)
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }

                            Loader {
                                id: inner
                                width: dockRoot.isVerticalEdge || !delegateRoot.isSeparator ? dockRoot.itemCellSize : 1
                                height: !dockRoot.isVerticalEdge || !delegateRoot.isSeparator ? dockRoot.itemCellSize : 1
                                x: dockRoot.isVerticalEdge ? (delegateRoot.width - width) / 2 : ((delegateRoot.width - width) / 2) + delegateRoot.visualOffset
                                y: dockRoot.isVerticalEdge ? ((delegateRoot.height - height) / 2) + delegateRoot.visualOffset : (delegateRoot.height - height) / 2
                                transformOrigin: Item.Center
                                scale: delegateRoot.fullExtent > 0 ? delegateRoot.extent / delegateRoot.fullExtent : 0
                                sourceComponent: delegateRoot.isSeparator ? separatorComponent : dockItemComponent
                            }

                            Binding {
                                target: inner.item
                                property: "modelData"
                                value: delegateRoot.payload
                                when: inner.item !== null
                            }

                            readonly property string itemKey: _key
                            readonly property bool isPinned: delegateRoot.payload ? !!delegateRoot.payload.isPinned : false
                            readonly property string appId: delegateRoot.payload ? (delegateRoot.payload.appId ?? "") : ""
                            readonly property var toplevels: inner.item ? inner.item.toplevels : []
                        }
                    }
                }

                DockSection {
                    active: Config.floatingDock.showTrash || Config.floatingDock.showMusicPlayer
                    sourceComponent: DockSeparator {}
                }

                DockSection {
                    active: Config.floatingDock.showMusicPlayer
                    sourceComponent: DockMusicPlayer {
                        dockRoot: pill
                        atEnd: !Config.floatingDock.showTrash
                    }
                }

                DockSection {
                    id: trashLoader
                    active: Config.floatingDock.showTrash
                    sourceComponent: DockTrashBin {
                        dockRoot: pill
                        hoverPopup: hoverPopup
                        onBusyChanged: dockRoot.trashBusy = busy
                        onFileHoveringChanged: dockRoot.trashFileHovering = fileHovering
                    }
                }
            }
        }
    }

    Component {
        id: separatorComponent

        Item {
            property var modelData
            readonly property var toplevels: []
            width: dockRoot.isVerticalEdge ? dockRoot.itemCellSize : 1
            height: dockRoot.isVerticalEdge ? 1 : dockRoot.itemCellSize

            Rectangle {
                anchors.centerIn: parent
                width: dockRoot.isVerticalEdge ? dockRoot.itemCellSize * 0.6 : 1
                height: dockRoot.isVerticalEdge ? 1 : dockRoot.itemCellSize * 0.6
                radius: 0.5
                color: Qt.alpha(Colors.md3.outline_variant, 0.6)
            }

            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }
        }
    }

    Component {
        id: dockItemComponent

        DockItem {
            dockRoot: pill
            hoverPopup: hoverPopup
        }
    }

    DockHover {
        id: hoverPopup
        dockRoot: pill
        dockModel: dockModelImpl
        dockEdge: dockRoot.edge
    }
}
