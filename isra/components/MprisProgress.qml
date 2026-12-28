pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Mpris

QtObject {
    id: root

    property var player: null
    property bool active: true
    property int interval: 1000

    property real progress: 0

    function resetTo(target: real): void {
        resetAnim.stop();
        resetAnim.to = target;
        resetAnim.start();
    }

    function sync(): void {
        if (resetAnim.running)
            return;
        const p = root.player;
        if (!p || !p.length || p.length <= 0) {
            root.progress = 0;
            return;
        }
        const target = Math.max(0, Math.min(1, p.position / p.length));
        if (target < root.progress - 0.05)
            root.resetTo(target);
        else if (target === 0 || target === 1 || Math.abs(target - root.progress) >= 0.008)
            root.progress = target;
    }

    property bool _ready: false
    onPlayerChanged: if (root._ready) root.resetTo(0)
    Component.onCompleted: {
        root._ready = true;
        root.player?.positionChanged();
        root.sync();
    }

    readonly property NumberAnimation _resetAnim: NumberAnimation {
        id: resetAnim
        target: root
        property: "progress"
        duration: 380
        easing.type: Easing.OutCubic
    }

    readonly property Connections _playerConn: Connections {
        target: root.player ?? null
        function onTrackTitleChanged(): void {
            root.resetTo(0);
        }
        function onPositionChanged(): void {
            root.sync();
        }
    }

    readonly property Timer _tick: Timer {
        interval: root.interval
        repeat: true
        running: root.active && !!root.player && root.player.playbackState === MprisPlaybackState.Playing && !resetAnim.running
        onTriggered: {
            root.player?.positionChanged();
            root.sync();
        }
    }
}
