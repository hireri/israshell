pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.components
import "../../services/presetUtils.js" as PresetUtils

ClippingRectangle {
    id: root

    property var preview: null

    radius: 14
    antialiasing: true
    color: "transparent"
    implicitWidth: 320
    implicitHeight: 180

    readonly property var _p: root.preview ?? ({})
    readonly property var pal: _p.palette ?? (_p.darkMode === false ? PresetUtils.FALLBACK_LIGHT_PALETTE : PresetUtils.FALLBACK_DARK_PALETTE)
    readonly property var _bar: _p.bar ?? ({})
    readonly property var _dock: _p.dock ?? ({})

    readonly property int _barMode: _bar.mode ?? 0
    readonly property int _barPos: _bar.position ?? 0
    readonly property int _barTransparency: _bar.transparency ?? 1
    readonly property real _barOutline: _bar.outline ?? 1
    readonly property int _frameW: Math.max(4, Math.min(10, Math.round((_bar.frameThickness ?? 8) * 0.35)))
    readonly property int _barH: 15

    readonly property bool _isTopBar: _barPos === 0
    readonly property bool _isFloatingBar: _barMode === 2
    readonly property bool _isChromebookBar: _barMode === 3
    readonly property bool _isFrameBar: _barMode === 4 && _barTransparency !== 2
    readonly property bool _isMelted: (_bar.meltPanels ?? true) && (_barMode === 0 || _barMode === 1 || _barMode === 4) && _barTransparency !== 2
    readonly property bool _hasOutline: _barOutline > 0 && _barTransparency !== 2

    readonly property real _blurOpacity: Math.max(0.15, Math.min(1.0, _p.blurOpacity ?? 1.0))
    readonly property bool _useFrostedBlur: Boolean(_p.blurEffects) && (_blurOpacity < 0.99 || _barTransparency === 2)
    readonly property color _panelFill: Qt.alpha(pal.surface_container, _blurOpacity)
    readonly property color _barFill: Qt.alpha(pal.surface_container, _barTransparency === 2 ? 0.25 : _blurOpacity)
    readonly property color _outlineCol: Qt.alpha(pal.outline, 0.55 * Math.min(1, Math.max(0.4, _barOutline)))

    readonly property bool _dockEnabled: Boolean(_dock.enabled)
    readonly property int _dockEdge: _dock.edge ?? 1
    readonly property int _dockMeltMode: _dock.melt ?? 0
    readonly property bool _dockMelted: _dockMeltMode === 1 || (_dockMeltMode === 0 && _isMelted)

    readonly property bool _barInMelt: _isFrameBar || _isMelted
    readonly property bool _useMelt: _barInMelt || (_dockEnabled && _dockMelted)

    signal _backdropChanged()

    onWidthChanged: _backdropChanged()
    onHeightChanged: _backdropChanged()
    on_UseFrostedBlurChanged: _backdropChanged()

    component GlassFill: Item {
        id: glass
        property color fillColor: root._panelFill
        property rect sampleRect: Qt.rect(0, 0, 0, 0)
        anchors.fill: parent

        ShaderEffectSource {
            id: blurSample
            anchors.fill: parent
            visible: root._useFrostedBlur
            sourceItem: root._useFrostedBlur ? blurEffect : null
            sourceRect: glass.sampleRect
            hideSource: true
            live: false

            Connections {
                target: root
                function on_BackdropChanged() { blurSample.scheduleUpdate(); }
            }
            onSourceRectChanged: scheduleUpdate()
            onVisibleChanged: if (visible) scheduleUpdate()
            Component.onCompleted: if (visible) scheduleUpdate()
        }

        Rectangle {
            anchors.fill: parent
            color: glass.fillColor
        }
    }

    component DockSep: Rectangle {
        width: dockShape.isHorizontal ? 1 : (dockShape.tile - 2)
        height: dockShape.isHorizontal ? (dockShape.tile - 2) : 1
        color: Qt.alpha(root.pal.outline, 0.45)
    }

    Item {
        id: wallpaperLayer
        anchors.fill: parent
        layer.enabled: root._useFrostedBlur
        layer.smooth: true

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Qt.tint(root.pal.surface, Qt.alpha(root.pal.primary, 0.22)) }
                GradientStop { position: 1.0; color: Qt.tint(root.pal.surface, Qt.alpha(root.pal.tertiary, 0.12)) }
            }
        }

        Image {
            id: wallImg
            anchors.fill: parent
            source: root._p.wallpaper ? "file://" + root._p.wallpaper : ""
            fillMode: Image.PreserveAspectCrop
            smooth: true
            mipmap: true
            asynchronous: true
            sourceSize: Qt.size(560, 315)
            visible: status === Image.Ready
            onStatusChanged: if (status === Image.Ready) root._backdropChanged()
        }
    }

    MultiEffect {
        id: blurEffect
        anchors.fill: parent
        visible: root._useFrostedBlur
        source: root._useFrostedBlur ? wallpaperLayer : null
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        autoPaddingEnabled: false
    }

    readonly property var _meltPanels: {
        if (!root._useMelt)
            return [];
        const list = [];
        if (root._isMelted) {
            list.push({
                x: sidePanel.x,
                y: sidePanel.y,
                width: sidePanel.width,
                height: sidePanel.height,
                edge: root._isTopBar ? 0 : 1,
                depth: sidePanel.height
            });
        }
        if (root._dockEnabled && root._dockMelted) {
            list.push({
                x: dockShape.x,
                y: dockShape.y,
                width: dockShape.width,
                height: dockShape.height,
                edge: root._dockEdge,
                depth: dockShape.isHorizontal ? dockShape.height : dockShape.width
            });
        }
        return list;
    }

    readonly property real _meltInnerX1: root._isFrameBar ? root._frameW : 0
    readonly property real _meltInnerX2: root.width - (root._isFrameBar ? root._frameW : 0)
    readonly property real _meltInnerY1: root._isFrameBar
        ? (root._isTopBar ? root._barH : root._frameW)
        : (root._barInMelt && root._isTopBar ? root._barH : 0)
    readonly property real _meltInnerY2: root.height - (root._isFrameBar
        ? (root._isTopBar ? root._frameW : root._barH)
        : (root._barInMelt && !root._isTopBar ? root._barH : 0))
    readonly property real _meltBarLine: root._barInMelt
        ? (root._isTopBar ? root._barH : (root.height - root._barH))
        : (root._isTopBar ? 0 : root.height)

    MeltFrame {
        id: meltMaskShape
        anchors.fill: parent
        visible: root._useMelt && root._useFrostedBlur
        innerX1: root._meltInnerX1
        innerX2: root._meltInnerX2
        innerY1: root._meltInnerY1
        innerY2: root._meltInnerY2
        innerRadius: root._isFrameBar ? 8 : 0
        barLine: root._meltBarLine
        barEdge: root._isTopBar ? 0 : 1
        panels: root._meltPanels
        meltRadius: 9
        fillet: 8
        frameColor: "white"
        outlineColor: "transparent"
    }

    ShaderEffectSource {
        id: meltMaskSrc
        anchors.fill: parent
        visible: false
        sourceItem: (root._useMelt && root._useFrostedBlur) ? meltMaskShape : null
        hideSource: true
        live: true
    }

    MultiEffect {
        anchors.fill: parent
        visible: root._useMelt && root._useFrostedBlur
        source: (root._useMelt && root._useFrostedBlur) ? blurEffect : null
        maskEnabled: true
        maskSource: meltMaskSrc
    }

    MeltFrame {
        anchors.fill: parent
        visible: root._useMelt
        innerX1: root._meltInnerX1
        innerX2: root._meltInnerX2
        innerY1: root._meltInnerY1
        innerY2: root._meltInnerY2
        innerRadius: root._isFrameBar ? 8 : 0
        barLine: root._meltBarLine
        barEdge: root._isTopBar ? 0 : 1
        panels: root._meltPanels
        meltRadius: 9
        fillet: 8
        frameColor: root._barFill
        outlineColor: root._hasOutline ? root._outlineCol : "transparent"
    }

    ClippingRectangle {
        id: sidePanel
        readonly property int frameInset: root._isFrameBar ? root._frameW : 0
        readonly property int floatGap: 8

        width: Math.round(parent.width * 0.34)
        height: Math.round(parent.height * 0.58)
        x: parent.width - width - frameInset - (root._isMelted ? 0 : floatGap)
        y: root._isTopBar
            ? (root._isMelted ? root._barH : (root._barH + (root._isFloatingBar ? 13 : 7)))
            : (parent.height - root._barH - height - (root._isMelted ? 0 : (root._isFloatingBar ? 13 : 7)))

        topLeftRadius: (!root._isMelted || !root._isTopBar) ? 10 : 0
        bottomLeftRadius: (!root._isMelted || root._isTopBar) ? 10 : 0
        topRightRadius: root._isMelted ? 0 : 10
        bottomRightRadius: root._isMelted ? 0 : 10
        antialiasing: true
        color: "transparent"

        GlassFill {
            visible: !root._isMelted
            sampleRect: Qt.rect(sidePanel.x, sidePanel.y, sidePanel.width, sidePanel.height)
        }

        Rectangle {
            visible: root._hasOutline && !root._isMelted
            anchors.fill: parent
            topLeftRadius: sidePanel.topLeftRadius
            bottomLeftRadius: sidePanel.bottomLeftRadius
            topRightRadius: sidePanel.topRightRadius
            bottomRightRadius: sidePanel.bottomRightRadius
            color: "transparent"
            border.width: 1
            border.color: root._outlineCol
        }

        Column {
            anchors { fill: parent; margins: 8 }
            spacing: 6

            Rectangle {
                width: parent.width
                height: 16
                radius: 5
                color: root.pal.primary
            }

            Row {
                width: parent.width
                spacing: 5
                Rectangle { width: (parent.width - 5) / 2; height: 14; radius: 5; color: root.pal.secondary }
                Rectangle { width: (parent.width - 5) / 2; height: 14; radius: 5; color: root.pal.tertiary }
            }

            Rectangle {
                width: parent.width
                height: 11
                radius: 4
                color: Qt.alpha(root.pal.surface_container_high, 0.9)
                border.width: root._hasOutline ? 1 : 0
                border.color: Qt.alpha(root.pal.outline, 0.35)

                Rectangle {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 3 }
                    width: parent.width * 0.45
                    height: 5
                    radius: 2.5
                    color: Qt.alpha(root.pal.on_surface, 0.55)
                }
            }
        }
    }

    ClippingRectangle {
        id: barShape
        visible: !root._barInMelt
        x: root._isFloatingBar ? 8 : 0
        y: root._isTopBar
            ? (root._isFloatingBar ? 6 : 0)
            : (parent.height - height - (root._isFloatingBar ? 6 : 0))
        width: parent.width - (root._isFloatingBar ? 16 : 0)
        height: root._barH

        topLeftRadius: root._isFloatingBar ? height / 2 : (!root._isTopBar && root._isChromebookBar ? 8 : 0)
        topRightRadius: topLeftRadius
        bottomLeftRadius: root._isFloatingBar ? height / 2 : (root._isTopBar && root._isChromebookBar ? 8 : 0)
        bottomRightRadius: bottomLeftRadius
        antialiasing: true
        color: "transparent"

        GlassFill {
            fillColor: root._barFill
            sampleRect: Qt.rect(barShape.x, barShape.y, barShape.width, barShape.height)
        }

        Rectangle {
            visible: root._hasOutline && root._isFloatingBar
            anchors.fill: parent
            radius: barShape.height / 2
            color: "transparent"
            border.width: 1
            border.color: root._outlineCol
        }

        Rectangle {
            visible: root._hasOutline && !root._isFloatingBar
            anchors {
                left: parent.left
                right: parent.right
                top: root._isTopBar ? undefined : parent.top
                bottom: root._isTopBar ? parent.bottom : undefined
            }
            height: 1
            color: root._outlineCol
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root._isTopBar
            ? ((root._isFloatingBar ? 6 : 0) + (root._barH - height) / 2)
            : (parent.height - (root._isFloatingBar ? 6 : 0) - root._barH + (root._barH - height) / 2)
        spacing: 3

        Rectangle { width: 4; height: 4; radius: 2; color: Qt.alpha(root.pal.on_surface, 0.35) }
        Rectangle { width: 14; height: 4; radius: 2; color: root.pal.primary }
        Rectangle { width: 4; height: 4; radius: 2; color: Qt.alpha(root.pal.on_surface, 0.35) }
    }

    ClippingRectangle {
        id: dockShape
        visible: root._dockEnabled
        readonly property bool isHorizontal: root._dockEdge === 0 || root._dockEdge === 1
        readonly property int frameInset: root._isFrameBar ? root._frameW : 0
        readonly property int edgeGap: root._dockMelted ? frameInset : (frameInset + 6)
        readonly property int barOffset: root._barH + (root._isFloatingBar ? 12 : (root._dockMelted ? 0 : 6))
        readonly property int tile: Math.max(9, Math.min(13, Math.round((root._dock.iconSize ?? 32) * 0.34)))
        readonly property bool showLauncher: root._dock.showLauncher ?? true
        readonly property bool showTrash: Boolean(root._dock.showTrash)
        readonly property bool showMusic: Boolean(root._dock.showMusicPlayer)

        width: dockContent.implicitWidth + 10
        height: dockContent.implicitHeight + 10

        topLeftRadius: (root._dockMelted && (root._dockEdge === 0 || root._dockEdge === 2)) ? 0 : 7
        topRightRadius: (root._dockMelted && (root._dockEdge === 0 || root._dockEdge === 3)) ? 0 : 7
        bottomLeftRadius: (root._dockMelted && (root._dockEdge === 1 || root._dockEdge === 2)) ? 0 : 7
        bottomRightRadius: (root._dockMelted && (root._dockEdge === 1 || root._dockEdge === 3)) ? 0 : 7
        antialiasing: true
        color: "transparent"

        x: root._dockEdge === 2
            ? edgeGap
            : (root._dockEdge === 3 ? parent.width - width - edgeGap : Math.round((parent.width - width) / 2))
        y: root._dockEdge === 0
            ? (root._isTopBar ? barOffset : edgeGap)
            : (root._dockEdge === 1
                ? parent.height - height - (!root._isTopBar ? barOffset : edgeGap)
                : Math.round((parent.height - height) / 2))

        GlassFill {
            visible: !root._dockMelted
            sampleRect: Qt.rect(dockShape.x, dockShape.y, dockShape.width, dockShape.height)
        }

        Rectangle {
            visible: root._hasOutline && !root._dockMelted
            anchors.fill: parent
            topLeftRadius: dockShape.topLeftRadius
            topRightRadius: dockShape.topRightRadius
            bottomLeftRadius: dockShape.bottomLeftRadius
            bottomRightRadius: dockShape.bottomRightRadius
            color: "transparent"
            border.width: 1
            border.color: root._outlineCol
        }

        Grid {
            id: dockContent
            anchors.centerIn: parent
            columns: dockShape.isHorizontal ? 10 : 1
            spacing: 4
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter

            Rectangle { visible: dockShape.showLauncher; width: dockShape.tile; height: dockShape.tile; radius: width / 2; color: root.pal.primary }
            DockSep { visible: dockShape.showLauncher }

            Rectangle { width: dockShape.tile; height: dockShape.tile; radius: 3.5; color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.primary, 0.32)) }
            Rectangle { width: dockShape.tile; height: dockShape.tile; radius: 3.5; color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.secondary, 0.42)) }
            Rectangle { width: dockShape.tile; height: dockShape.tile; radius: 3.5; color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.tertiary, 0.42)) }

            DockSep { visible: dockShape.showMusic }

            Rectangle {
                visible: dockShape.showMusic
                width: dockShape.isHorizontal ? (dockShape.tile * 2 + 4) : dockShape.tile
                height: dockShape.isHorizontal ? dockShape.tile : (dockShape.tile * 2 + 4)
                radius: 3.5
                color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.primary, 0.28))

                Rectangle {
                    x: 2
                    y: 2
                    width: dockShape.tile - 4
                    height: dockShape.tile - 4
                    radius: 2
                    color: root.pal.primary
                }
            }

            DockSep { visible: dockShape.showTrash }

            Rectangle {
                visible: dockShape.showTrash
                width: dockShape.tile
                height: dockShape.tile
                radius: 3.5
                color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.outline, 0.45))
            }
        }
    }
}
