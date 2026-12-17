pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.style
import qs.icons
import qs.services

Item {
    id: root

    property var controller: null

    readonly property bool isOpen: controller ? controller.isOpen : false

    readonly property real cardR: 20
    readonly property real pad: 14

    anchors.fill: parent

    readonly property var win: root.controller?.panelWindow ?? null
    readonly property bool melt: win?.meltActive ?? false
    anchors.topMargin: melt && Config.bar.position === 0 ? win.barHeight : 0
    anchors.bottomMargin: melt && Config.bar.position === 1 ? win.barHeight : 0
    clip: melt

    readonly property real meltTop: Math.max(root.y + wrapper.y + card.y, root.y)
    readonly property real meltBottom: Math.min(root.y + wrapper.y + card.y + card.height, root.y + root.height)
    readonly property real meltVisible: Math.max(0, meltBottom - meltTop)

    MeltReporter {
        win: root.win
        key: "keyboard"
        rect: Qt.rect(root.x + wrapper.x, root.meltTop, wrapper.width, root.meltVisible)
        active: root.melt && (root.isOpen || root.meltVisible > 0.5)
    }

    property bool _titleSlotA: true
    property string _titleTextA: ""
    property string _titleTextB: ""
    property int _titleDir: 1
    property bool _titleInitialized: false

    function _syncTitle(nextTitle: string): void {
        if (nextTitle === "")
            return;
        if (!root._titleInitialized) {
            root._titleTextA = nextTitle;
            root._titleTextB = nextTitle;
            root._titleSlotA = true;
            titleTextAItem.y = 0;
            titleTextAItem.opacity = 1;
            titleTextBItem.y = 0;
            titleTextBItem.opacity = 0;
            root._titleInitialized = true;
            return;
        }
        const current = root._titleSlotA ? root._titleTextA : root._titleTextB;
        if (nextTitle === current)
            return;

        titleTransition.stop();
        root._titleDir = KeyboardService.lastDirection >= 0 ? 1 : -1;
        if (root._titleSlotA) {
            root._titleTextB = nextTitle;
            titleTextBItem.y = root._titleDir * 8;
            titleTextBItem.opacity = 0;
            titleTextAItem.y = 0;
            titleTextAItem.opacity = 1;
        } else {
            root._titleTextA = nextTitle;
            titleTextAItem.y = root._titleDir * 8;
            titleTextAItem.opacity = 0;
            titleTextBItem.y = 0;
            titleTextBItem.opacity = 1;
        }
        root._titleSlotA = !root._titleSlotA;
        titleTransition.restart();
    }

    Component.onCompleted: root._syncTitle(KeyboardService.activeLabel)

    Connections {
        target: KeyboardService
        function onActiveLabelChanged(): void {
            root._syncTitle(KeyboardService.activeLabel);
        }
    }

    ParallelAnimation {
        id: titleTransition
        NumberAnimation {
            target: titleTextAItem
            property: "y"
            to: root._titleSlotA ? 0 : -root._titleDir * 8
            duration: root._titleSlotA ? 220 : 170
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: titleTextAItem
            property: "opacity"
            to: root._titleSlotA ? 1 : 0
            duration: root._titleSlotA ? 200 : 130
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: titleTextBItem
            property: "y"
            to: root._titleSlotA ? -root._titleDir * 8 : 0
            duration: root._titleSlotA ? 170 : 220
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: titleTextBItem
            property: "opacity"
            to: root._titleSlotA ? 0 : 1
            duration: root._titleSlotA ? 130 : 200
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: keyHandler
        anchors.fill: parent
        focus: root.isOpen
        Keys.onEscapePressed: event => {
            event.accepted = true;
            if (root.controller)
                root.controller.close();
        }
        Keys.onLeftPressed: event => {
            event.accepted = true;
            KeyboardService.previous();
        }
        Keys.onRightPressed: event => {
            event.accepted = true;
            KeyboardService.next();
        }
    }

    onIsOpenChanged: if (isOpen) Qt.callLater(() => keyHandler.forceActiveFocus())

    Item {
        id: wrapper

        readonly property int layoutCount: KeyboardService.layouts.length
        readonly property real titleNaturalW: Math.max(
            eyebrowText.implicitWidth,
            root._titleSlotA ? titleTextAItem.implicitWidth : titleTextBItem.implicitWidth
        )
        readonly property real headerMinW: iconBadge.width + 10 + titleNaturalW + 14 + trailingBadge.width
        readonly property real segmentsMinW: KeyboardService.hasMultipleLayouts
            ? layoutCount * 54 + Math.max(0, layoutCount - 1) * 3
            : 0
        readonly property real innerW: Math.max(232, Math.min(310, Math.max(headerMinW, segmentsMinW)))
        readonly property real cardW: innerW + root.pad * 2

        width: cardW
        height: card.height

        readonly property real screenEdgeMargin: (root.controller?.panelWindow?.frameInset ?? 0) + (root.controller?.panelWindow?.panelGap ?? 12)

        anchors {
            top: Config.bar.position === 0 ? parent.top : undefined
            bottom: Config.bar.position === 1 ? parent.bottom : undefined
            topMargin: Config.bar.position === 0 && !root.melt ? (root.controller?.panelWindow?.barHeight ?? 0) + (root.controller?.panelWindow?.panelGap ?? 12) : 0
            bottomMargin: Config.bar.position === 1 && !root.melt ? (root.controller?.panelWindow?.barHeight ?? 0) + (root.controller?.panelWindow?.panelGap ?? 12) : 0
        }

        function _clamp(value, min, max) {
            return max >= min ? Math.max(min, Math.min(max, value)) : min;
        }

        function _screenWidth() {
            const screen = root.controller?.panelWindow?.screen;
            return (screen && screen.width > 0) ? screen.width : root.width;
        }

        x: {
            if (!root.controller)
                return 0;
            const mapped = root.controller.mapToItem(root, root.controller.width / 2, 0);
            const idealX = mapped.x - (wrapper.cardW / 2);
            return Math.round(wrapper._clamp(idealX, screenEdgeMargin, wrapper._screenWidth() - wrapper.cardW - screenEdgeMargin));
        }

        MouseArea {
            anchors.fill: parent
            onClicked: mouse => mouse.accepted = true
            onWheel: wheel => {
                if (wheel.angleDelta.y > 0)
                    KeyboardService.previous();
                else if (wheel.angleDelta.y < 0)
                    KeyboardService.next();
            }
        }

        ClippingRectangle {
            id: card
            property bool _ready: false
            Component.onCompleted: Qt.callLater(() => _ready = true)

            width: wrapper.cardW
            height: contentCol.implicitHeight + root.pad * 2
            radius: root.melt ? (root.win?.meltRadius ?? 18) : root.cardR

            y: {
                const open = _ready && root.isOpen;
                const edgeMargin = root.melt ? 0 : (root.controller?.panelWindow?.barHeight ?? 0);
                if (Config.bar.position === 0)
                    return open ? 0 : -(height + edgeMargin + 8);
                return open ? 0 : height + edgeMargin + 8;
            }
            Behavior on y {
                NumberAnimation { duration: 320; easing.type: Easing.OutExpo }
            }
            Behavior on height {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            color: root.melt ? "transparent" : Qt.alpha(Colors.md3.surface_container, Config.blurOpacity)
            border.width: root.melt ? 0 : 1
            border.color: Qt.alpha(Colors.md3.outline_variant, 0.5)
            clip: true

            Column {
                id: contentCol
                x: root.pad
                y: root.pad
                width: wrapper.innerW
                spacing: 12
                opacity: root.melt ? Math.max(0, Math.min(1, (root.meltVisible / Math.max(1, card.height) - 0.5) * 2)) : 1

                Item {
                    id: headerRow
                    width: contentCol.width
                    height: Math.max(iconBadge.height, headerTextCol.implicitHeight)

                    Rectangle {
                        id: iconBadge
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36
                        height: 36
                        radius: 18
                        color: Colors.md3.secondary_container

                        MaterialIcon {
                            anchors.centerIn: parent
                            name: "keyboard"
                            filled: !Config.quicksettings.outline
                            iconSize: 20
                            color: Colors.md3.on_secondary_container
                        }
                    }

                    Column {
                        id: headerTextCol
                        anchors.left: iconBadge.right
                        anchors.leftMargin: 10
                        anchors.right: trailingBadge.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            id: eyebrowText
                            width: parent.width
                            text: Localization.t("widgetService.keyboard_layout")
                            color: Colors.md3.on_surface_variant
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                        }

                        Item {
                            id: titleSlotContainer
                            width: parent.width
                            height: Math.max(titleTextAItem.implicitHeight, titleTextBItem.implicitHeight, 18)
                            clip: true

                            Text {
                                id: titleTextAItem
                                width: parent.width
                                text: root._titleTextA
                                color: Colors.md3.on_surface
                                font.family: Config.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                renderType: Text.NativeRendering
                            }

                            Text {
                                id: titleTextBItem
                                width: parent.width
                                text: root._titleTextB
                                color: Colors.md3.on_surface
                                font.family: Config.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                opacity: 0
                                renderType: Text.NativeRendering
                            }
                        }
                    }

                    Rectangle {
                        id: trailingBadge
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        width: badgeLabel.implicitWidth + 16
                        radius: height / 2
                        color: KeyboardService.hasMultipleLayouts
                            ? Colors.md3.surface_container_high
                            : Colors.md3.primary_container

                        Behavior on color {
                            ColorAnimation { duration: 150 }
                        }

                        Text {
                            id: badgeLabel
                            anchors.centerIn: parent
                            text: KeyboardService.hasMultipleLayouts
                                ? (KeyboardService.activeIndex + 1) + "/" + KeyboardService.layouts.length
                                : KeyboardService.code
                            color: KeyboardService.hasMultipleLayouts
                                ? Colors.md3.on_surface_variant
                                : Colors.md3.on_primary_container
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                            renderType: Text.NativeRendering
                        }
                    }
                }

                Row {
                    id: segmentsRow
                    visible: KeyboardService.hasMultipleLayouts
                    width: contentCol.width
                    spacing: 3

                    readonly property real smallRadius: 6
                    readonly property real chipHeight: 32
                    readonly property real fullRadius: chipHeight / 2

                    Repeater {
                        model: KeyboardService.layouts

                        delegate: Rectangle {
                            id: segChip
                            required property var modelData
                            required property int index

                            readonly property bool active: index === KeyboardService.activeIndex
                            readonly property bool isFirst: index === 0
                            readonly property bool isLast: index === KeyboardService.layouts.length - 1
                            readonly property int count: Math.max(1, KeyboardService.layouts.length)

                            height: segmentsRow.chipHeight
                            width: (segmentsRow.width - segmentsRow.spacing * (count - 1)) / count

                            topLeftRadius: (active || isFirst) ? segmentsRow.fullRadius : segmentsRow.smallRadius
                            bottomLeftRadius: (active || isFirst) ? segmentsRow.fullRadius : segmentsRow.smallRadius
                            topRightRadius: (active || isLast) ? segmentsRow.fullRadius : segmentsRow.smallRadius
                            bottomRightRadius: (active || isLast) ? segmentsRow.fullRadius : segmentsRow.smallRadius

                            color: active
                                ? Colors.md3.primary
                                : (segMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high)

                            Behavior on color {
                                ColorAnimation { duration: 160 }
                            }
                            Behavior on topLeftRadius {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }
                            Behavior on bottomLeftRadius {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }
                            Behavior on topRightRadius {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }
                            Behavior on bottomRightRadius {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: KeyboardService.shortCode(segChip.modelData)
                                color: segChip.active ? Colors.md3.on_primary : Colors.md3.on_surface_variant
                                font.family: Config.fontFamily
                                font.pixelSize: 12
                                font.weight: segChip.active ? Font.DemiBold : Font.Medium
                                font.features: { "tnum": 1 }
                                renderType: Text.NativeRendering

                                Behavior on color {
                                    ColorAnimation { duration: 160 }
                                }
                            }

                            MouseArea {
                                id: segMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: KeyboardService.select(segChip.index)
                            }
                        }
                    }
                }

                Text {
                    visible: KeyboardService.hasMultipleLayouts
                    width: contentCol.width
                    text: Localization.t("keyboardLayout.switch_hint")
                    color: Colors.md3.on_surface_variant
                    opacity: 0.72
                    font.family: Config.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    renderType: Text.NativeRendering
                }
            }
        }
    }
}
