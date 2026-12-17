pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.style
import qs.icons
import qs.services

Item {
    id: root

    property var panelWindow: QsWindow.window
    property var controllerRegistry: null

    readonly property string panelType: "keyboard"
    property bool isOpen: false

    readonly property bool wantsSpace: KeyboardService.available
    visible: root.wantsSpace
    implicitWidth: pill.width
    implicitHeight: 32

    readonly property string tooltipText: {
        const current = KeyboardService.activeLabel;
        if (current === "")
            return "";
        if (KeyboardService.hasMultipleLayouts && KeyboardService.nextCode !== "")
            return current + " · " + Localization.t("keyboardLayout.next").replace("%1", KeyboardService.nextCode);
        return current;
    }

    function close(): void {
        root.isOpen = false;
    }

    function toggle(): void {
        root.isOpen = !root.isOpen;
    }

    onIsOpenChanged: {
        if (root.isOpen) {
            KeyboardService.refresh();
            PanelService.opened(root, root.panelWindow?.screen);
        } else {
            PanelService.closed(root);
        }
    }

    property bool _codeSlotA: true
    property string _codeTextA: ""
    property string _codeTextB: ""
    property int _codeDir: 1
    property bool _codeInitialized: false

    function _syncCode(nextCode: string): void {
        if (nextCode === "")
            return;
        if (!root._codeInitialized) {
            root._codeTextA = nextCode;
            root._codeTextB = nextCode;
            root._codeSlotA = true;
            codeTextAItem.y = 0;
            codeTextAItem.opacity = 1;
            codeTextBItem.y = 0;
            codeTextBItem.opacity = 0;
            root._codeInitialized = true;
            return;
        }
        const current = root._codeSlotA ? root._codeTextA : root._codeTextB;
        if (nextCode === current)
            return;

        codeTransition.stop();
        root._codeDir = KeyboardService.lastDirection >= 0 ? 1 : -1;
        if (root._codeSlotA) {
            root._codeTextB = nextCode;
            codeTextBItem.y = root._codeDir * 10;
            codeTextBItem.opacity = 0;
            codeTextAItem.y = 0;
            codeTextAItem.opacity = 1;
        } else {
            root._codeTextA = nextCode;
            codeTextAItem.y = root._codeDir * 10;
            codeTextAItem.opacity = 0;
            codeTextBItem.y = 0;
            codeTextBItem.opacity = 1;
        }
        root._codeSlotA = !root._codeSlotA;
        codeTransition.restart();
        switchFeedback.restart();
    }

    Component.onCompleted: {
        PanelService.register(root, root.controllerRegistry, null, "");
        root._syncCode(KeyboardService.code);
    }

    Connections {
        target: KeyboardService
        function onCodeChanged(): void {
            root._syncCode(KeyboardService.code);
        }
    }

    ParallelAnimation {
        id: codeTransition
        NumberAnimation {
            target: codeTextAItem
            property: "y"
            to: root._codeSlotA ? 0 : -root._codeDir * 10
            duration: root._codeSlotA ? 220 : 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: codeTextAItem
            property: "opacity"
            to: root._codeSlotA ? 1 : 0
            duration: root._codeSlotA ? 200 : 140
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: codeTextBItem
            property: "y"
            to: root._codeSlotA ? -root._codeDir * 10 : 0
            duration: root._codeSlotA ? 180 : 220
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: codeTextBItem
            property: "opacity"
            to: root._codeSlotA ? 0 : 1
            duration: root._codeSlotA ? 140 : 200
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: switchFeedback
        SequentialAnimation {
            NumberAnimation {
                target: barIcon
                property: "scale"
                to: 0.84
                duration: 80
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: barIcon
                property: "scale"
                to: 1.0
                duration: 180
                easing.type: Easing.OutBack
                easing.overshoot: 1.2
            }
        }
        SequentialAnimation {
            NumberAnimation {
                target: pulseOverlay
                property: "opacity"
                to: 0.16
                duration: 70
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: pulseOverlay
                property: "opacity"
                to: 0
                duration: 240
                easing.type: Easing.OutCubic
            }
        }
    }

    BarTooltip {
        id: tooltip
        panelWindow: root.panelWindow
        autoHover: true
        gap: 4
        showDelay: 0
        text: root.tooltipText
    }

    Rectangle {
        id: pill
        anchors.verticalCenter: parent.verticalCenter
        height: 32
        width: row.implicitWidth + 20
        radius: height / 2
        color: {
            if (root.isOpen) {
                Colors.md3.secondary_container
            } else if (Config.bar.transparentPills) {
                Qt.alpha(Colors.md3.secondary_container, 0)
            } else {
                Qt.alpha(Colors.md3.surface_container_high, Config.blurOpacity)
            }
        }

        Behavior on width {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: 150
            }
        }

        Rectangle {
            id: pulseOverlay
            anchors.fill: parent
            radius: parent.radius
            color: Colors.md3.primary
            opacity: 0
        }

        property color fgColor: root.isOpen ? Colors.md3.on_secondary_container : Colors.md3.on_surface

        Behavior on fgColor {
            ColorAnimation {
                duration: 150
            }
        }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6

            MaterialIcon {
                id: barIcon
                anchors.verticalCenter: parent.verticalCenter
                name: "keyboard"
                filled: !Config.quicksettings.outline
                iconSize: 20
                color: pill.fgColor
                transformOrigin: Item.Center
            }

            Item {
                id: codeSlotContainer
                anchors.verticalCenter: parent.verticalCenter
                width: root._codeSlotA ? codeTextAItem.implicitWidth : codeTextBItem.implicitWidth
                height: Math.max(codeTextAItem.implicitHeight, codeTextBItem.implicitHeight)
                clip: true

                Behavior on width {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                }

                Text {
                    id: codeTextAItem
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root._codeTextA
                    color: pill.fgColor
                    font.family: Config.fontFamily
                    font.pixelSize: 14
                    font.features: { "tnum": 1 }
                    renderType: Text.NativeRendering
                }

                Text {
                    id: codeTextBItem
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root._codeTextB
                    color: pill.fgColor
                    font.family: Config.fontFamily
                    font.pixelSize: 14
                    font.features: { "tnum": 1 }
                    opacity: 0
                    renderType: Text.NativeRendering
                }
            }
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    KeyboardService.next();
                } else {
                    root.toggle();
                }
            }
            onWheel: wheel => {
                if (wheel.angleDelta.y > 0)
                    KeyboardService.previous();
                else if (wheel.angleDelta.y < 0)
                    KeyboardService.next();
            }
        }
    }
}
