pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick.Effects
import Quickshell.Services.Mpris

import qs.style
import qs.services
import qs.icons
import "PlayerIcon.js" as PlayerIcon

Item {
    id: root

    property var player: null
    property bool pinned: false
    property bool showPin: true
    property bool showVisualizer: true
    property bool suppressAnimations: false

    signal pinToggled

    property bool outlined: true
    property bool flat: false
    property real flatCorner: 0
    property bool _flatBottom: false
    readonly property real pad: 14
    implicitWidth: 380
    implicitHeight: flat ? 128 : 160

    readonly property string artUrl: player?.trackArtUrl ?? ""

    onPlayerChanged: {
        snapToPosition();
    }

    onVisibleChanged: {
        if (!visible) {
            cavaBars = Array(cavaBarCount).fill(0);
        }
    }

    onArtUrlChanged: MediaPlayerState.ensureColors(artUrl)
    Component.onCompleted: MediaPlayerState.ensureColors(artUrl)

    readonly property bool darkMode: typeof Config.darkMode !== "undefined" ? Config.darkMode : true

    readonly property var _dominantColor: MediaPlayerState.resolvedColor(artUrl)
    readonly property color dominantColor: _dominantColor ?? Colors.md3.primary

    readonly property var _scheme: {
        if (_dominantColor === null) {
            return {
                surface: Colors.md3.surface_container_high,
                surfaceContainer: Colors.md3.surface_container,
                surfaceContainerHigh: Colors.md3.surface_container_highest,
                primary: Colors.md3.primary,
                onPrimary: Colors.md3.on_primary,
                primaryContainer: Colors.md3.primary_container,
                onPrimaryContainer: Colors.md3.on_primary_container,
                onSurface: Colors.md3.on_surface,
                onSurfaceVariant: Colors.md3.on_surface_variant,
                outline: Colors.md3.outline_variant
            };
        }
        return ColorUtils.m3CardScheme(dominantColor, darkMode);
    }

    readonly property color colSurface: _scheme.surface ?? Colors.md3.surface_container_high
    readonly property color colSurfaceContainer: _scheme.surfaceContainer ?? Colors.md3.surface_container
    readonly property color colSurfaceContainerHigh: _scheme.surfaceContainerHigh ?? Colors.md3.surface_container_highest
    readonly property color colPrimary: _scheme.primary ?? Colors.md3.primary
    readonly property color colOnPrimary: _scheme.onPrimary ?? Colors.md3.on_primary
    readonly property color colPrimaryContainer: _scheme.primaryContainer ?? Colors.md3.primary_container
    readonly property color colOnPrimaryContainer: _scheme.onPrimaryContainer ?? Colors.md3.on_primary_container
    readonly property color colOnSurface: _scheme.onSurface ?? Colors.md3.on_surface
    readonly property color colOnSurfaceVariant: _scheme.onSurfaceVariant ?? Colors.md3.on_surface_variant
    readonly property color colOutline: _scheme.outline ?? Colors.md3.outline_variant

    readonly property color colHoverTint: Qt.rgba(colOnSurface.r, colOnSurface.g, colOnSurface.b, 0.12)
    readonly property color colBarFill: colPrimary
    readonly property color colBarTrack: Qt.rgba(colPrimary.r, colPrimary.g, colPrimary.b, 0.35)
    readonly property color _overlayBase: darkMode ? Qt.rgba(0, 0, 0, 1) : Qt.rgba(1, 1, 1, 1)

    property real currentPosition: 0
    property bool _isDragging: false
    property real _dragProgress: 0
    property string _prevTitle: ""
    property real progress: 0
    property real _displayLength: 1

    NumberAnimation {
        id: trackChangeAnim
        target: root
        property: "progress"
        to: 0
        duration: 380
        easing.type: Easing.OutCubic
    }

    Timer {
        id: skipSyncTimer
        interval: 380
        onTriggered: root.snapToPosition()
    }

    function handleTrackChange() {
        trackChangeAnim.restart();
        skipSyncTimer.restart();
    }

    function snapToPosition() {
        if (!root.player) {
            progress = 0;
            _displayLength = 1;
            return;
        }
        const pos = root.player.position ?? 0;
        const len = root.player.length ?? 0;
        if (len <= 0) {
            progress = 0;
            return;
        }
        _displayLength = len;
        progress = Math.max(0, Math.min(pos / len, 1));
    }

    Timer {
        id: smoothPosTimer
        interval: 16
        repeat: true
        running: root.visible && root.player !== null && root.player.playbackState === MprisPlaybackState.Playing && !trackChangeAnim.running && !root._isDragging
        onTriggered: {
            if (root.player) {
                root.player.positionChanged();
                const len = root.player.length ?? 0;
                if (len > 0) {
                    root._displayLength = len;
                    root.progress = Math.max(0, Math.min(root.player.position / len, 1));
                }
            }
        }
    }

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPlaybackStateChanged() {
            if (trackChangeAnim.running)
                return;
            root.snapToPosition();
        }
        function onTrackTitleChanged() {
            root.handleTrackChange();
        }
    }

    function formatTime(secs, totalSecs) {
        const s = Math.max(0, Math.floor(secs));
        const ref = totalSecs !== undefined ? Math.max(s, Math.floor(totalSecs)) : s;
        const hrs = Math.floor(s / 3600);
        const mins = Math.floor((s % 3600) / 60);
        const secsRem = s % 60;
        const hasHours = ref >= 3600;

        if (hasHours) {
            return hrs + ":" + String(mins).padStart(2, "0") + ":" + String(secsRem).padStart(2, "0");
        }
        return mins + ":" + String(secsRem).padStart(2, "0");
    }

    function getIconSource(player) {
        return PlayerIcon.getIconSource(player, DesktopEntries);
    }

    readonly property real displayProgress: {
        const raw = root._isDragging ? root._dragProgress : root.progress;
        return Math.max(0, Math.min(raw, 1));
    }

    readonly property int cavaBarCount: 20
    property var cavaBars: Array(cavaBarCount).fill(0)

    property var _cavaSmoothed: Array(cavaBarCount).fill(0)

    Process {
        id: cavaProc
        property string _buf: ""

        command: ["bash", "-c", `cava -p /dev/stdin <<'CAVAEOF'
[general]
bars = ${root.cavaBarCount}
channels = mono
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 1000
CAVAEOF`]
        running: root.showVisualizer && root.visible && root.player !== null

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => {
                const parts = line.trim().split(";").filter(s => s !== "");
                if (parts.length < 2)
                    return;
                const vals = parts.map(s => {
                    const v = parseInt(s, 10);
                    return isNaN(v) ? 0 : Math.max(0, Math.min(v, 1000));
                });
                while (vals.length < root.cavaBarCount)
                    vals.push(0);
                const mono = vals.slice(0, root.cavaBarCount);
                const half = Math.floor(root.cavaBarCount / 2);
                const left = mono.slice(0, half).reverse();
                const right = mono.slice(0, half);
                root.cavaBars = left.concat(right);
            }
        }
    }

    ClippingRectangle {
        id: card
        anchors.fill: parent
        radius: root.flat ? 0 : 24
        topLeftRadius: root.flat ? root.flatCorner : radius
        topRightRadius: topLeftRadius
        bottomLeftRadius: radius
        bottomRightRadius: bottomLeftRadius
        color: root.flat ? "transparent" : root.colSurface
        Behavior on color {
            enabled: !root.suppressAnimations
            ColorAnimation {
                duration: 500
                easing.type: Easing.OutCubic
            }
        }

        CrossfadeArt {
            id: bgClip
            visible: !root.flat
            anchors.fill: parent
            radius: card.radius
            url: root.artUrl
            blurEnabled: true
            blurAmount: 1.0
            blurMax: 30
            renderSize: Qt.size(120, 120)
            fadeDuration: 380
        }

        Rectangle {
            visible: !root.flat
            anchors.fill: parent
            color: Qt.rgba(root._overlayBase.r, root._overlayBase.g, root._overlayBase.b, 0.5)
            Behavior on color {
                ColorAnimation {
                    duration: 400
                }
            }
        }
        Rectangle {
            visible: !root.flat
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: parent.height * 0.45
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(root._overlayBase.r, root._overlayBase.g, root._overlayBase.b, 0.45)
                }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(root._overlayBase.r, root._overlayBase.g, root._overlayBase.b, 0.0)
                }
            }
        }
        Rectangle {
            visible: !root.flat
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
            }
            height: parent.height * 0.65
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(root._overlayBase.r, root._overlayBase.g, root._overlayBase.b, 0.0)
                }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(root._overlayBase.r, root._overlayBase.g, root._overlayBase.b, 0.65)
                }
            }
        }

        Item {
            id: topRow
            visible: !root.flat
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 13
                leftMargin: root.pad
                rightMargin: root.pad
            }
            height: 22

            ClippingRectangle {
                id: smallCover
                width: 22
                height: 22
                radius: 5
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.1)

                Image {
                    anchors {
                        fill: parent
                        margins: 2
                    }
                    source: root.getIconSource(root.player)
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(44, 44)
                    cache: true
                    asynchronous: true
                }
                Image {
                    anchors.fill: parent
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(44, 44)
                    cache: true
                    asynchronous: true
                    opacity: status === Image.Ready && root.artUrl !== "" ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 200
                        }
                    }
                }
            }

            Text {
                anchors {
                    left: smallCover.right
                    leftMargin: 7
                    right: timestampLabel.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                text: root.player?.trackAlbum ?? ""
                color: root.colOnSurfaceVariant
                font.pixelSize: 11
                font.family: Config.fontFamily
                elide: Text.ElideRight
                Behavior on color {
                    ColorAnimation {
                        duration: 400
                    }
                }
            }

            Text {
                id: timestampLabel
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                text: root.formatTime(root.displayProgress * root._displayLength, root._displayLength) + " / " + root.formatTime(root._displayLength)
                color: root.colOnSurfaceVariant
                font.pixelSize: 11
                font.family: Config.fontFamily
                font.features: {
                    "tnum": 1
                }
                Behavior on color {
                    ColorAnimation {
                        duration: 400
                    }
                }
            }
        }

        Item {
            id: middleRow
            anchors {
                left: parent.left
                right: parent.right
                top: root.flat ? parent.top : topRow.bottom
                topMargin: root.flat ? 14 : 0
                bottom: bottomRow.top
                bottomMargin: root.flat ? 10 : 0
                leftMargin: root.pad
                rightMargin: root.pad
            }

            readonly property bool isPlaying: root.player?.playbackState === MprisPlaybackState.Playing

            Item {
                id: flatCover
                visible: root.flat
                width: root.flat ? 64 : 0
                height: 64
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                ClippingRectangle {
                    anchors.fill: parent
                    radius: 16
                    color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.1)
                    MaterialIcon {
                        anchors.centerIn: parent
                        iconSize: 24
                        name: "music-note"
                        color: root.colOnSurfaceVariant
                    }
                    CrossfadeArt {
                        anchors.fill: parent
                        url: root.flat ? root.artUrl : ""
                        blurEnabled: false
                        renderSize: Qt.size(128, 128)
                        fadeDuration: 380
                    }
                }
            }

            Column {
                anchors {
                    left: flatCover.right
                    leftMargin: root.flat ? 14 : 0
                    right: playBtn.left
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                spacing: 4

                XfadeText {
                    target: root.player?.trackTitle ?? "Nothing playing"
                    textColor: root.colOnSurface
                    pixelSize: 19
                    fontWeight: Font.Medium
                }
                XfadeText {
                    target: root.player?.trackArtist ?? ""
                    textColor: root.colOnSurfaceVariant
                    pixelSize: 12
                }
                Text {
                    visible: root.flat
                    width: parent.width
                    text: timestampLabel.text
                    color: root.colOnSurfaceVariant
                    opacity: 0.7
                    font.pixelSize: 11
                    font.family: Config.fontFamily
                    font.features: {
                        "tnum": 1
                    }
                }
            }

            Rectangle {
                id: playBtn
                width: root.flat ? 52 : 44
                height: width
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                radius: middleRow.isPlaying ? width * 0.3 : width / 2
                color: root.colPrimary

                Behavior on radius {
                    enabled: !root.suppressAnimations
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color {
                    enabled: !root.suppressAnimations
                    ColorAnimation {
                        duration: 400
                    }
                }

                MaterialIcon {
                    name: "play-pause"
                    anchors.centerIn: parent
                    iconSize: 20
                    filled: middleRow.isPlaying
                    color: root.colOnPrimary
                    transitionType: "wipe-right"

                    Behavior on color {
                        ColorAnimation {
                            duration: 400
                        }
                    }
                }

                MouseArea {
                    id: playMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.player?.togglePlaying();
                        root.snapToPosition();
                    }
                }
            }
        }

        Item {
            id: bottomRow
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                bottomMargin: 12
                leftMargin: root.pad
                rightMargin: root.pad
            }
            height: 28

            Item {
                id: prevBtn
                width: 28
                height: 28
                anchors {
                    left: shuffleBtn.right
                    leftMargin: shuffleBtn.visible ? 2 : 0
                    verticalCenter: parent.verticalCenter
                }
                opacity: (root.player?.canGoPrevious ?? false) ? 1.0 : 0.4
                Behavior on opacity {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: prevMa.containsMouse && (root.player?.canGoPrevious ?? false) ? root.colHoverTint : "transparent"
                    Behavior on color {
                        ColorAnimation {
                            duration: 120
                        }
                    }
                }

                MaterialIcon {
                    name: "next-prev"
                    anchors.centerIn: parent
                    iconSize: 16
                    filled: false
                    color: root.colOnSurface
                    Behavior on color {
                        ColorAnimation {
                            duration: 400
                        }
                    }
                }

                MouseArea {
                    id: prevMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: (root.player?.canGoPrevious ?? false) ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (!(root.player?.canGoPrevious ?? false))
                            return;
                        root.player.previous();
                        root.handleTrackChange();
                        skipSyncTimer.restart();
                    }
                }
            }

            Item {
                id: scrubber
                anchors {
                    left: prevBtn.right
                    leftMargin: 8
                    right: nextBtn.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                height: 28

                property bool scrubHover: false
                property real thumbW: Config.bar.playerWavy ? 4 : scrubHover ? 2 : 0
                property real thumbGap: Config.bar.playerWavy ? 0 : scrubHover ? 4 : 2

                Behavior on thumbW {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on thumbGap {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    id: barLeft
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                    }
                    width: root.displayProgress * (parent.width - scrubber.thumbW - scrubber.thumbGap * 2)
                    height: 4
                    radius: 3
                    color: Config.bar.playerWavy ? "transparent" : root.colBarFill
                    Behavior on height {
                        NumberAnimation {
                            duration: 150
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 400
                        }
                    }
                }

                Loader {
                    active: Config.bar.playerWavy
                    anchors.verticalCenter: parent.verticalCenter
                    width: scrubber.width
                    height: 12
                    sourceComponent: WavyBar {
                        fillWidth: barLeft.width
                        playing: root.visible && root.opacity > 0 && root.player?.playbackState === MprisPlaybackState.Playing
                        color: root.colBarFill
                        Behavior on color {
                            ColorAnimation {
                                duration: 400
                            }
                        }
                    }
                }

                Rectangle {
                    id: thumbRect
                    anchors.verticalCenter: parent.verticalCenter
                    x: barLeft.width + scrubber.thumbGap - (Config.bar.playerWavy ? Math.min(1, barLeft.width, Math.max(0, scrubber.width - scrubber.thumbW - barLeft.width)) : 0)
                    width: scrubber.thumbW
                    height: scrubber.scrubHover ? 16 : 14
                    radius: Config.bar.playerWavy ? width / 2 : 1
                    color: root.colPrimary
                    Behavior on height {
                        NumberAnimation {
                            duration: 150
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 400
                        }
                    }
                }

                Rectangle {
                    anchors {
                        left: thumbRect.right
                        leftMargin: scrubber.thumbGap
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    height: 4
                    radius: 3
                    color: root.colBarTrack
                    Behavior on height {
                        NumberAnimation {
                            duration: 150
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 400
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: (root.player?.canSeek ?? false) ? Qt.SizeHorCursor : Qt.ArrowCursor
                    onEntered: scrubber.scrubHover = true
                    onExited: if (!pressed)
                        scrubber.scrubHover = false
                    onPressed: mouse => {
                        if (!(root.player?.canSeek ?? false))
                            return;
                        root._isDragging = true;
                        root._dragProgress = Math.max(0, Math.min(mouse.x / width, 1));
                    }
                    onPositionChanged: mouse => {
                        if (root._isDragging)
                            root._dragProgress = Math.max(0, Math.min(mouse.x / width, 1));
                    }
                    onReleased: mouse => {
                        if (root._isDragging && (root.player?.canSeek ?? false)) {
                            root.player.position = root._dragProgress * (root._displayLength);
                            root.snapToPosition();
                        }
                        root._isDragging = false;
                        scrubber.scrubHover = containsMouse;
                    }
                }
            }

            Item {
                id: nextBtn
                width: 28
                height: 28
                anchors {
                    right: repeatBtn.left
                    rightMargin: repeatBtn.visible ? 2 : 0
                    verticalCenter: parent.verticalCenter
                }
                opacity: (root.player?.canGoNext ?? false) ? 1.0 : 0.4
                Behavior on opacity {
                    NumberAnimation {
                        duration: 150
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: nextMa.containsMouse && (root.player?.canGoNext ?? false) ? root.colHoverTint : "transparent"
                    Behavior on color {
                        ColorAnimation {
                            duration: 120
                        }
                    }
                }

                MaterialIcon {
                    name: "next-prev"
                    anchors.centerIn: parent
                    iconSize: 16
                    filled: true
                    color: root.colOnSurface
                    Behavior on color {
                        ColorAnimation {
                            duration: 400
                        }
                    }
                }

                MouseArea {
                    id: nextMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: (root.player?.canGoNext ?? false) ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (!(root.player?.canGoNext ?? false))
                            return;
                        root.player.next();
                        root.handleTrackChange();
                        skipSyncTimer.restart();
                    }
                }
            }

            ToggleBtn {
                id: shuffleBtn
                anchors {
                    left: parent.left
                    verticalCenter: parent.verticalCenter
                }
                visible: root.player?.shuffleSupported ?? false
                icon: "shuffle"
                active: root.player?.shuffle ?? false
                onClicked: root.player.shuffle = !root.player.shuffle
            }

            ToggleBtn {
                id: repeatBtn
                anchors {
                    right: pinBtn.left
                    rightMargin: pinBtn.visible ? 4 : 0
                    verticalCenter: parent.verticalCenter
                }
                visible: root.player?.loopSupported ?? false
                icon: root.player?.loopState === MprisLoopState.Track ? "repeat-one" : "repeat"
                active: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                onClicked: root.player.loopState = root.player.loopState === MprisLoopState.None ? MprisLoopState.Playlist : root.player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
            }

            Item {
                id: pinBtn
                width: visible ? 28 : 0
                height: 28
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                visible: root.showPin && !root.flat

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: root.pinned ? root.colPrimary : pinMa.containsMouse ? root.colHoverTint : "transparent"
                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    text: "󰐃"
                    font.family: Config.fontFamily
                    font.pixelSize: 13
                    color: root.pinned ? root.colOnPrimary : root.colOnSurfaceVariant
                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                }
                Tooltip {
                    flat: true
                    text: root.pinned ? Localization.t("tooltip.unpin_player") : Localization.t("tooltip.pin_player")
                }

                MouseArea {
                    id: pinMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pinToggled()
                }
            }
        }

        CavaVisualizer {
            id: cavaViz
            anchors.fill: parent
            visible: root.showVisualizer
            opacity: root.player !== null ? (root.flat ? 0.16 : 0.28) : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 600
                    easing.type: Easing.OutCubic
                }
            }

            values: root.cavaBars
            maxValue: 1000
            cavaColor: root.colPrimary
            overrideMaxHeight: root.flat ? height * 0.45 : height
            style: ({
                    enabled: true,
                    position: 0,
                    renderType: "curve",
                    curveType: "smooth",
                    drawFill: true,
                    drawStroke: true,
                    colorStyle: "solid",
                    opacity: 0.5
                })
        }

        Rectangle {
            anchors.fill: parent
            radius: card.radius
            color: "transparent"
            visible: !root.flat
            border.width: root.outlined ? 1 : 0
            border.color: root.colOutline
            Behavior on border.color {
                ColorAnimation {
                    duration: 500
                }
            }
        }
    }

    component ToggleBtn: Item {
        id: tb
        property string icon: ""
        property bool active: false
        signal clicked
        width: visible ? 28 : 0
        height: 28

        MaterialIcon {
            name: tb.icon
            anchors.centerIn: parent
            iconSize: 16
            color: tb.active ? root.colPrimary : root.colOnSurfaceVariant
            transitionType: "none"
            Behavior on color {
                ColorAnimation {
                    duration: 150
                }
            }
        }
        MouseArea {
            id: tbMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tb.clicked()
        }
    }

    component XfadeText: Item {
        id: xft
        property string target: ""
        property color textColor: root.colOnSurface
        property int pixelSize: 14
        property int fontWeight: Font.Normal
        implicitHeight: xCurr.implicitHeight
        width: parent.width

        onTargetChanged: {
            xPrev.text = xCurr.text;
            xPrev.opacity = 1;
            xPrev.x = 0;
            xCurr.text = target;
            xCurr.opacity = 0;
            xCurr.x = 8;
            xAnim.restart();
        }

        Text {
            id: xPrev
            width: parent.width
            opacity: 0
            x: 0
            color: xft.textColor
            font.pixelSize: xft.pixelSize
            font.weight: xft.fontWeight
            font.family: Config.fontFamily
            elide: Text.ElideRight
        }
        Text {
            id: xCurr
            width: parent.width
            opacity: 1
            x: 0
            color: xft.textColor
            font.pixelSize: xft.pixelSize
            font.weight: xft.fontWeight
            font.family: Config.fontFamily
            elide: Text.ElideRight
            Component.onCompleted: text = xft.target
        }

        ParallelAnimation {
            id: xAnim
            NumberAnimation {
                target: xPrev
                property: "opacity"
                to: 0
                duration: 140
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: xPrev
                property: "x"
                to: -8
                duration: 140
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: xCurr
                property: "opacity"
                to: 1
                duration: 260
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: xCurr
                property: "x"
                to: 0
                duration: 260
                easing.type: Easing.OutCubic
            }
        }
    }
}