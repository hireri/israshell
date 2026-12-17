import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real fillWidth: width
    property bool playing: true
    property real strokeWidth: 4
    property real waveAmplitude: 2.5
    property real waveLength: 24
    property color color

    readonly property real _amp: playing ? waveAmplitude : 0
    property real _ampAnim: _amp
    Behavior on _ampAnim {
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutCubic
        }
    }

    property real phase: 0
    NumberAnimation on phase {
        from: 0
        to: 1
        duration: 1400
        loops: Animation.Infinite
        running: root.visible && (root.playing || root._ampAnim > 0.01)
    }

    readonly property var _wave: {
        const pts = [];
        const cy = root.height / 2;
        const pad = root.strokeWidth / 2;
        const w = Math.max(0, root.fillWidth);
        const n = Math.max(1, Math.ceil(w / 2));
        for (let i = 0; i <= n; i++) {
            const x = w * i / n;
            pts.push(Qt.point(x + pad, cy + root._ampAnim * Math.sin(2 * Math.PI * (x / root.waveLength - root.phase))));
        }
        return pts;
    }

    Shape {
        x: -root.strokeWidth / 2
        width: root.width + root.strokeWidth
        height: root.height
        layer.enabled: true
        layer.samples: 4

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.color
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: root._wave
            }
        }
    }

    Rectangle {
        width: root.strokeWidth
        height: width
        radius: width / 2
        x: -root.strokeWidth / 2
        y: root.height / 2 + root._ampAnim * Math.sin(-2 * Math.PI * root.phase) - height / 2
        color: root.color
        visible: root.fillWidth > 0
    }
}
