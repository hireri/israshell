pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.style
import "../../services/presetUtils.js" as PresetUtils

ClippingRectangle {
    id: root

    property var preview: null

    radius: 14
    antialiasing: true
    color: "transparent"

    readonly property var _p: root.preview ?? ({})
    readonly property bool _dark: _p.darkMode !== undefined ? Boolean(_p.darkMode) : true
    readonly property var _fallbackPal: _dark ? PresetUtils.FALLBACK_DARK_PALETTE : PresetUtils.FALLBACK_LIGHT_PALETTE

    function _pickColor(key) {
        const raw = root._p.palette ? root._p.palette[key] : "";
        if (typeof raw === "string") {
            const s = raw.trim();
            if (s.length > 0 && s.toLowerCase() !== "transparent")
                return s;
        }
        return root._fallbackPal[key];
    }

    readonly property var pal: ({
        primary: _pickColor("primary"),
        secondary: _pickColor("secondary"),
        tertiary: _pickColor("tertiary"),
        surface: _pickColor("surface"),
        surface_container: _pickColor("surface_container"),
        surface_container_high: _pickColor("surface_container_high"),
        on_surface: _pickColor("on_surface"),
        outline: _pickColor("outline")
    })

    readonly property var _bar: _p.bar ?? ({})
    readonly property int _barMode: _bar.mode !== undefined ? Number(_bar.mode) : 0
    readonly property int _barPos: _bar.position !== undefined ? Number(_bar.position) : 0
    readonly property int _barTransparency: _bar.transparency !== undefined ? Number(_bar.transparency) : 1
    readonly property real _barOutline: _bar.outline !== undefined ? Number(_bar.outline) : 1
    readonly property bool _barMeltPref: _bar.meltPanels !== undefined ? Boolean(_bar.meltPanels) : true
    readonly property int _frameW: _bar.frameThickness !== undefined
        ? Math.max(4, Math.min(10, Math.round(Number(_bar.frameThickness) * 0.35)))
        : 5

    readonly property bool _isTopBar: _barPos === 0
    readonly property bool _isFloatingBar: _barMode === 2
    readonly property bool _isChromebookBar: _barMode === 3
    readonly property bool _isFrameBar: _barMode === 4 && _barTransparency !== 2
    readonly property bool _isJoinedMode: (_barMode === 0 || _barMode === 1 || _barMode === 4) && _barTransparency !== 2
    readonly property bool _isMelted: _barMeltPref && _isJoinedMode

    readonly property int _barH: 15
    readonly property bool _hasOutline: _barOutline > 0 && _barTransparency !== 2

    readonly property bool _blurEffects: Boolean(_p.blurEffects)
    readonly property real _blurOpacity: _p.blurOpacity !== undefined
        ? Math.max(0.15, Math.min(1.0, Number(_p.blurOpacity)))
        : 1.0
    readonly property bool _useFrostedBlur: _blurEffects && (_blurOpacity < 0.99 || _barTransparency === 2)

    readonly property real _barAlpha: _barTransparency === 2 ? 0.25 : _blurOpacity
    readonly property color _panelFill: Qt.alpha(root.pal.surface_container, root._blurOpacity)
    readonly property color _barFill: Qt.alpha(root.pal.surface_container, root._barAlpha)
    readonly property color _outlineCol: Qt.alpha(root.pal.outline, 0.55 * Math.min(1, Math.max(0.4, _barOutline)))

    readonly property var _dock: _p.dock ?? ({})
    readonly property bool _dockEnabled: Boolean(_dock.enabled)
    readonly property int _dockEdge: _dock.edge !== undefined ? Number(_dock.edge) : 1
    readonly property int _dockIconSize: _dock.iconSize !== undefined ? Number(_dock.iconSize) : 32
    readonly property int _dockMeltMode: _dock.melt !== undefined ? Number(_dock.melt) : 0
    readonly property bool _dockMelted: _dockMeltMode === 1 || (_dockMeltMode === 0 && _isMelted)
    readonly property bool _dockShowLauncher: _dock.showLauncher !== undefined ? Boolean(_dock.showLauncher) : true
    readonly property bool _dockShowTrash: Boolean(_dock.showTrash)
    readonly property bool _dockShowMusicPlayer: Boolean(_dock.showMusicPlayer)

    readonly property string _wallpaper: typeof _p.wallpaper === "string" ? _p.wallpaper : ""

    implicitWidth: 320
    implicitHeight: 180

    Item {
        id: wallpaperLayer
        anchors.fill: parent
        layer.enabled: root._useFrostedBlur
        layer.smooth: true

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop {
                    position: 0.0
                    color: Qt.tint(root.pal.surface, Qt.alpha(root.pal.primary, 0.22))
                }
                GradientStop {
                    position: 1.0
                    color: Qt.tint(root.pal.surface, Qt.alpha(root.pal.tertiary, 0.12))
                }
            }
        }

        Image {
            id: wallImg
            anchors.fill: parent
            source: root._wallpaper !== "" ? "file://" + root._wallpaper : ""
            fillMode: Image.PreserveAspectCrop
            smooth: true
            mipmap: true
            asynchronous: true
            sourceSize: Qt.size(560, 315)
            visible: status === Image.Ready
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

    Item {
        id: frameLayer
        visible: root._isFrameBar
        anchors.fill: parent

        ShaderEffectSource {
            anchors.fill: parent
            visible: root._useFrostedBlur
            sourceItem: root._useFrostedBlur ? blurEffect : null
            hideSource: true
            live: true
        }

        Rectangle {
            anchors.fill: parent
            color: root._barFill
        }

        ClippingRectangle {
            id: frameViewport
            anchors {
                fill: parent
                topMargin: root._isTopBar ? root._barH : root._frameW
                bottomMargin: root._isTopBar ? root._frameW : root._barH
                leftMargin: root._frameW
                rightMargin: root._frameW
            }
            radius: 8
            antialiasing: true
            color: "transparent"

            ShaderEffectSource {
                x: -frameViewport.x
                y: -frameViewport.y
                width: root.width
                height: root.height
                sourceItem: root._isFrameBar ? wallpaperLayer : null
                live: true
            }

            Rectangle {
                visible: root._hasOutline
                anchors.fill: parent
                radius: frameViewport.radius
                color: "transparent"
                border.width: 1
                border.color: root._outlineCol
            }
        }
    }

    ClippingRectangle {
        id: sidePanel
        readonly property int frameInset: root._isFrameBar ? root._frameW : 0
        readonly property int floatGap: 8

        width: Math.round(parent.width * 0.34)
        height: Math.round(parent.height * 0.58)

        x: root._isMelted
            ? (parent.width - width - frameInset)
            : (parent.width - width - frameInset - floatGap)
        y: root._isTopBar
            ? (root._isMelted ? root._barH : (root._barH + (root._isFloatingBar ? 13 : 7)))
            : (root._isMelted
                ? (parent.height - root._barH - height)
                : (parent.height - root._barH - height - (root._isFloatingBar ? 13 : 7)))

        topLeftRadius: (!root._isMelted || !root._isTopBar) ? 10 : 0
        bottomLeftRadius: (!root._isMelted || root._isTopBar) ? 10 : 0
        topRightRadius: root._isMelted ? 0 : 10
        bottomRightRadius: root._isMelted ? 0 : 10
        antialiasing: true
        color: "transparent"

        ShaderEffectSource {
            anchors.fill: parent
            visible: root._useFrostedBlur
            sourceItem: root._useFrostedBlur ? blurEffect : null
            sourceRect: Qt.rect(sidePanel.x, sidePanel.y, sidePanel.width, sidePanel.height)
            hideSource: true
            live: true
        }

        Rectangle {
            anchors.fill: parent
            color: root._panelFill
        }

        Rectangle {
            visible: root._hasOutline && !root._isMelted
            anchors.fill: parent
            radius: 10
            color: "transparent"
            border.width: 1
            border.color: root._outlineCol
        }

        Rectangle {
            visible: root._hasOutline && root._isMelted
            anchors {
                fill: parent
                rightMargin: -1
                topMargin: root._isTopBar ? -1 : 0
                bottomMargin: root._isTopBar ? 0 : -1
            }
            topLeftRadius: sidePanel.topLeftRadius
            bottomLeftRadius: sidePanel.bottomLeftRadius
            topRightRadius: 0
            bottomRightRadius: 0
            color: "transparent"
            border.width: 1
            border.color: root._outlineCol
        }

        Column {
            anchors {
                fill: parent
                margins: 8
            }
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

                Rectangle {
                    width: (parent.width - 5) / 2
                    height: 14
                    radius: 5
                    color: root.pal.secondary
                }

                Rectangle {
                    width: (parent.width - 5) / 2
                    height: 14
                    radius: 5
                    color: root.pal.tertiary
                }
            }

            Rectangle {
                width: parent.width
                height: 11
                radius: 4
                color: Qt.alpha(root.pal.surface_container_high, 0.9)
                border.width: root._hasOutline ? 1 : 0
                border.color: Qt.alpha(root.pal.outline, 0.35)

                Rectangle {
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                        leftMargin: 3
                    }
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
        visible: !root._isFrameBar
        x: root._isFloatingBar ? 8 : 0
        y: root._isTopBar
            ? (root._isFloatingBar ? 6 : 0)
            : (parent.height - height - (root._isFloatingBar ? 6 : 0))
        width: parent.width - (root._isFloatingBar ? 16 : 0)
        height: root._barH

        topLeftRadius: root._isFloatingBar ? height / 2 : (!root._isTopBar && root._isChromebookBar ? 8 : 0)
        topRightRadius: root._isFloatingBar ? height / 2 : (!root._isTopBar && root._isChromebookBar ? 8 : 0)
        bottomLeftRadius: root._isFloatingBar ? height / 2 : (root._isTopBar && root._isChromebookBar ? 8 : 0)
        bottomRightRadius: root._isFloatingBar ? height / 2 : (root._isTopBar && root._isChromebookBar ? 8 : 0)
        antialiasing: true
        color: "transparent"

        ShaderEffectSource {
            anchors.fill: parent
            visible: root._useFrostedBlur
            sourceItem: root._useFrostedBlur ? blurEffect : null
            sourceRect: Qt.rect(barShape.x, barShape.y, barShape.width, barShape.height)
            hideSource: true
            live: true
        }

        Rectangle {
            anchors.fill: parent
            color: root._barFill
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
                rightMargin: root._isMelted ? (sidePanel.width - 1) : 0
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

        Rectangle {
            width: 4
            height: 4
            radius: 2
            color: Qt.alpha(root.pal.on_surface, 0.35)
        }
        Rectangle {
            width: 14
            height: 4
            radius: 2
            color: root.pal.primary
        }
        Rectangle {
            width: 4
            height: 4
            radius: 2
            color: Qt.alpha(root.pal.on_surface, 0.35)
        }
    }

    component DockSep: Rectangle {
        width: dockShape.isHorizontal ? 1 : (dockShape.tile - 2)
        height: dockShape.isHorizontal ? (dockShape.tile - 2) : 1
        color: Qt.alpha(root.pal.outline, 0.45)
    }

    ClippingRectangle {
        id: dockShape
        visible: root._dockEnabled
        readonly property bool isHorizontal: root._dockEdge === 0 || root._dockEdge === 1
        readonly property int frameInset: root._isFrameBar ? root._frameW : 0
        readonly property int floatGap: 6
        readonly property int edgeGap: root._dockMelted ? frameInset : (frameInset + floatGap)
        readonly property int barOffset: root._barH + (root._isFloatingBar ? 12 : (root._dockMelted ? 0 : 6))
        readonly property int tile: Math.max(9, Math.min(13, Math.round(root._dockIconSize * 0.34)))
        readonly property int pad: 5

        width: dockContent.implicitWidth + pad * 2
        height: dockContent.implicitHeight + pad * 2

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

        ShaderEffectSource {
            anchors.fill: parent
            visible: root._useFrostedBlur
            sourceItem: root._useFrostedBlur ? blurEffect : null
            sourceRect: Qt.rect(dockShape.x, dockShape.y, dockShape.width, dockShape.height)
            hideSource: true
            live: true
        }

        Rectangle {
            anchors.fill: parent
            color: root._panelFill
        }

        Rectangle {
            visible: root._hasOutline
            anchors {
                fill: parent
                leftMargin: (root._dockMelted && root._dockEdge === 2) ? -1 : 0
                rightMargin: (root._dockMelted && root._dockEdge === 3) ? -1 : 0
                topMargin: (root._dockMelted && root._dockEdge === 0) ? -1 : 0
                bottomMargin: (root._dockMelted && root._dockEdge === 1) ? -1 : 0
            }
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

            Rectangle {
                visible: root._dockShowLauncher
                width: dockShape.tile
                height: dockShape.tile
                radius: width / 2
                color: root.pal.primary
            }

            DockSep { visible: root._dockShowLauncher }

            Rectangle {
                width: dockShape.tile
                height: dockShape.tile
                radius: 3
                color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.primary, 0.35))
            }
            Rectangle {
                width: dockShape.tile
                height: dockShape.tile
                radius: 3
                color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.secondary, 0.45))
            }
            Rectangle {
                width: dockShape.tile
                height: dockShape.tile
                radius: 3
                color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.tertiary, 0.45))
            }

            DockSep { visible: root._dockShowMusicPlayer }

            Rectangle {
                visible: root._dockShowMusicPlayer
                width: dockShape.isHorizontal ? (dockShape.tile * 2 + 4) : dockShape.tile
                height: dockShape.isHorizontal ? dockShape.tile : (dockShape.tile * 2 + 4)
                radius: 3.5
                color: Qt.tint(root.pal.surface_container_high, Qt.alpha(root.pal.primary, 0.25))

                Rectangle {
                    x: 2
                    y: 2
                    width: dockShape.tile - 4
                    height: dockShape.tile - 4
                    radius: 2
                    color: root.pal.primary
                }

                Rectangle {
                    visible: dockShape.isHorizontal
                    anchors {
                        right: parent.right
                        rightMargin: 3
                        verticalCenter: parent.verticalCenter
                    }
                    width: dockShape.tile - 2
                    height: 2.5
                    radius: 1.25
                    color: Qt.alpha(root.pal.on_surface, 0.6)
                }
            }

            DockSep { visible: root._dockShowTrash }

            Rectangle {
                visible: root._dockShowTrash
                width: dockShape.tile
                height: dockShape.tile
                radius: 3
                color: Qt.alpha(root.pal.on_surface, 0.2)
                border.width: 1
                border.color: Qt.alpha(root.pal.outline, 0.5)

                Rectangle {
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        top: parent.top
                        topMargin: 2.5
                    }
                    width: parent.width - 5
                    height: 1.5
                    radius: 0.75
                    color: Qt.alpha(root.pal.on_surface, 0.7)
                }
            }
        }
    }
}
