import QtQuick
import QtQuick.Controls.Basic
import qs.style

SettingRow {
    id: root

    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property string unit: ""
    property int decimals: 0

    signal moved(real value)

    settingType: "slider"
    applySignal: "moved"

    stack: root.compact

    function _format(v) {
        return root.decimals > 0
            ? v.toFixed(root.decimals) + root.unit
            : Math.round(v) + root.unit
    }

    function _parseAndCommit(str) {
        let s = str.trim();
        if (root.unit.length > 0 && s.endsWith(root.unit))
            s = s.slice(0, s.length - root.unit.length).trim();

        const v = parseFloat(s);
        if (!isNaN(v)) {
            const clamped = Math.max(root.from, Math.min(root.to, v));
            // Never assign root.value here: that would destroy the owner's
            // `value: Config.…` binding and leave this row frozen on a stale
            // number. Just emit and let the owner feed the new value back.
            root.moved(clamped);
        }
        valueField.text = root._format(root.value);
    }

    Row {
        spacing: 10
        anchors.verticalCenter: root.stack ? undefined : parent?.verticalCenter
        width: root.stack ? root.contentWidth : implicitWidth

        TrackSlider {
            id: slider
            from: root.from
            to: root.to
            stepSize: root.stepSize
            value: root.value
            implicitWidth: root.stack ? Math.max(60, root.contentWidth - valueBox.width - parent.spacing) : 150
            anchors.verticalCenter: parent.verticalCenter

            onMoved: root.moved(slider.value)
        }

        Rectangle {
            id: valueBox
            implicitWidth: root.compact ? 42 : 48
            implicitHeight: root.compact ? 24 : 28
            anchors.verticalCenter: parent.verticalCenter
            radius: 6
            color: valueField.activeFocus ? Colors.md3.surface_container_high : Qt.alpha(Colors.md3.surface_container_high, 0)

            Behavior on border.color {
                ColorAnimation {
                    duration: 120
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: 80
                }
            }

            TextInput {
                id: valueField
                anchors.fill: parent
                anchors.margins: 1
                text: root._format(root.value)
                font.family: Config.fontMonospace
                font.pixelSize: root.compact ? 10 : 11
                color: Colors.md3.on_surface
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true
                clip: true

                Keys.onReturnPressed: {
                    root._parseAndCommit(valueField.text);
                    focus = false;
                }
                Keys.onEscapePressed: {
                    text = root._format(root.value);
                    focus = false;
                }
                onActiveFocusChanged: {
                    if (!activeFocus)
                        root._parseAndCommit(valueField.text);
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: {
                    valueField.forceActiveFocus();
                    valueField.selectAll();
                }
            }
        }
    }

    onValueChanged: {
        if (!valueField.activeFocus)
            valueField.text = _format(value)
    }
}
