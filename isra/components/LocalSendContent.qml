pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.style
import qs.icons
import qs.services
import qs.windows.components

Item {
    id: root

    property var controller: null

    readonly property bool isOpen: controller ? controller.isOpen : false

    readonly property real cardW: 360
    readonly property real cardR: 24

    readonly property var devices: LocalSendService.devices
    readonly property var attached: LocalSendService.attachedFiles

    readonly property bool showIncoming: !!LocalSendService.pendingIncoming
    readonly property bool showPin: !!LocalSendService.pinRequest
    readonly property bool showTransfer: LocalSendService.transferring
    readonly property bool showWaiting: LocalSendService.awaitingPeer
    readonly property bool busy: showIncoming || showPin || showTransfer || showWaiting

    readonly property bool showError: LocalSendService.resultIsError && !busy
    readonly property bool showDone: (LocalSendService.resultIsOk || LocalSendService.resultIsNeutral) && !busy
    readonly property bool showPicker: Config.localsend.enabled && !busy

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
        key: "localsend"
        rect: Qt.rect(root.x + wrapper.x, root.meltTop, wrapper.width, root.meltVisible)
        active: root.melt && (root.isOpen || root.meltVisible > 0.5)
    }

    function plural(n, noun) {
        return n + " " + noun + (n === 1 ? "" : "s");
    }

    function fileIconFor(name) {
        const ext = (name.split(".").pop() ?? "").toLowerCase();
        if (["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif", "tiff", "ico"].includes(ext))
            return "image";
        if (["mp4", "mkv", "webm", "mov", "avi", "m4v"].includes(ext))
            return "video";
        if (["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac"].includes(ext))
            return "queue-music";
        if (["sh", "py", "js", "ts", "qml", "c", "cpp", "h", "rs", "go", "json", "yaml", "yml", "toml", "html", "css"].includes(ext))
            return "terminal";
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar"].includes(ext))
            return "folder-zip";
        if (["pdf", "txt", "md", "doc", "docx", "odt", "rtf"].includes(ext))
            return "description";
        return "question-mark";
    }

    function humanSize(bytes) {
        if (!bytes || bytes <= 0)
            return "0 B";
        const units = ["B", "KB", "MB", "GB"];
        let i = 0;
        let v = bytes;
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024;
            i++;
        }
        return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i];
    }

    Item {
        id: keyHandler
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: event => {
            event.accepted = true;
            if (root.controller)
                root.controller.close();
        }
    }

    onIsOpenChanged: if (isOpen) Qt.callLater(() => keyHandler.forceActiveFocus())

    Item {
        id: wrapper
        width: root.cardW
        height: card.height

        readonly property real screenEdgeMargin: (root.controller?.panelWindow?.frameInset ?? 0) + (root.controller?.panelWindow?.panelGap ?? 12)

        anchors {
            top: Config.bar.position === 0 ? parent.top : undefined
            bottom: Config.bar.position === 1 ? parent.bottom : undefined
            topMargin: Config.bar.position === 0 && !root.melt ? (root.controller?.panelWindow.barHeight ?? 0) + (root.controller?.panelWindow?.panelGap ?? 12) : 0
            bottomMargin: Config.bar.position === 1 && !root.melt ? (root.controller?.panelWindow.barHeight ?? 0) + (root.controller?.panelWindow?.panelGap ?? 12) : 0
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
            const widgetItem = root.controller.widgetItem;
            const mapped = widgetItem.mapToItem(root, widgetItem.width / 2, 0);
            const idealX = mapped.x - (root.cardW / 2);
            return Math.round(wrapper._clamp(idealX, screenEdgeMargin, wrapper._screenWidth() - root.cardW - screenEdgeMargin));
        }

        MouseArea {
            anchors.fill: parent
            onClicked: mouse => mouse.accepted = true
        }

        ClippingRectangle {
            id: card
            property bool _ready: false
            Component.onCompleted: Qt.callLater(() => _ready = true)

            width: root.cardW
            height: content.implicitHeight + 2
            radius: root.melt ? root.win.meltRadius : root.cardR

            y: {
                const open = _ready && root.isOpen;
                const edgeMargin = root.melt ? 0 : (root.controller?.panelWindow.barHeight ?? 0);
                if (Config.bar.position === 0)
                    return open ? 0 : -(height + edgeMargin + 8);
                return open ? 0 : height + edgeMargin + 8;
            }
            Behavior on y {
                NumberAnimation { duration: 350; easing.type: Easing.OutExpo }
            }
            Behavior on height {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            color: root.melt ? "transparent" : Qt.alpha(Colors.md3.surface_container, Config.blurOpacity)
            border.width: root.melt ? 0 : 1
            border.color: Qt.alpha(Colors.md3.on_surface, 0.3)
            clip: true

            ColumnLayout {
                id: content
                opacity: root.melt ? Math.max(0, Math.min(1, (root.meltVisible / card.height - 0.5) * 2)) : 1
                width: root.cardW
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.bottomMargin: 10

                    Text {
                        Layout.fillWidth: true
                        text: Localization.t("qsTileService.localsend")
                        font.family: Config.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        color: Colors.md3.on_surface
                    }

                    Md3Switch {
                        checked: LocalSendService.ready
                        enabled: LocalSendService.reachable
                        onToggled: v => LocalSendService.setEnabled(v)
                    }

                    Rectangle {
                        width: 32; height: 32; radius: 16
                        color: settingsMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high
                        Behavior on color { ColorAnimation { duration: 100 } }
                        MaterialIcon {
                            anchors.centerIn: parent
                            name: "settings"
                            iconSize: 18
                            color: Colors.md3.on_surface_variant
                        }
                        MouseArea {
                            id: settingsMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["qs", "-c", "isra", "ipc", "call", "settings", "open", "system"]);
                                if (root.controller)
                                    root.controller.close();
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.showIncoming
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.margins: 16
                        Layout.topMargin: 2
                        radius: 16
                        color: Colors.md3.tertiary_container
                        implicitHeight: incomingCol.implicitHeight + 28

                        ColumnLayout {
                            id: incomingCol
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                LsAvatar {
                                    deviceType: LocalSendService.pendingIncoming?.deviceType ?? ""
                                    bg: Qt.alpha(Colors.md3.on_tertiary_container, 0.14)
                                    fg: Colors.md3.on_tertiary_container
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        text: LocalSendService.pendingIncoming?.from ?? Localization.t("localSend.a_device")
                                        font.family: Config.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: Colors.md3.on_tertiary_container
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            const inc = LocalSendService.pendingIncoming;
                                            const n = inc?.fileCount ?? (inc?.files?.length ?? 0);
                                            const bytes = inc?.totalBytes ?? 0;
                                            return "wants to send " + root.plural(n, "file") + (bytes ? " · " + root.humanSize(bytes) : "");
                                        }
                                        font.family: Config.fontFamily
                                        font.pixelSize: 11
                                        color: Colors.md3.on_tertiary_container
                                        opacity: 0.75
                                    }
                                }
                            }

                            ColumnLayout {
                                id: incomingFilesCol
                                Layout.fillWidth: true
                                Layout.leftMargin: 46
                                spacing: 4

                                readonly property var allFiles: LocalSendService.pendingIncoming?.files ?? []
                                readonly property int maxShown: 5

                                Repeater {
                                    model: incomingFilesCol.allFiles.slice(0, incomingFilesCol.maxShown)
                                    delegate: RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.fileName ?? modelData.name ?? Localization.t("localSend.file")
                                            font.family: Config.fontFamily
                                            font.pixelSize: 11
                                            opacity: 0.85
                                            color: Colors.md3.on_tertiary_container
                                            elide: Text.ElideMiddle
                                        }
                                        Text {
                                            text: root.humanSize(modelData.size ?? 0)
                                            font.family: Config.fontMonospace
                                            font.pixelSize: 11
                                            opacity: 0.85
                                            color: Colors.md3.on_tertiary_container
                                        }
                                    }
                                }

                                Text {
                                    visible: incomingFilesCol.allFiles.length > incomingFilesCol.maxShown
                                    text: (incomingFilesCol.allFiles.length - incomingFilesCol.maxShown) === 1 ? Localization.t("localSend.one_more_file") : Localization.t("localSend.more_files_count").arg(incomingFilesCol.allFiles.length - incomingFilesCol.maxShown)
                                    font.family: Config.fontFamily
                                    font.pixelSize: 11
                                    opacity: 0.7
                                    color: Colors.md3.on_tertiary_container
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 8
                                Item { Layout.fillWidth: true }

                                LsTextButton {
                                    text: Localization.t("localSendPopover.decline")
                                    textColor: Colors.md3.on_tertiary_container
                                    onClicked: LocalSendService.confirmReceive(LocalSendService.pendingIncoming?.sessionId ?? "", false)
                                }
                                LsFilledButton {
                                    text: Localization.t("localSendPopover.accept")
                                    bg: Colors.md3.tertiary
                                    fg: Colors.md3.on_tertiary
                                    onClicked: LocalSendService.confirmReceive(LocalSendService.pendingIncoming?.sessionId ?? "", true)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.topMargin: 2
                    visible: root.showError
                    radius: 16
                    color: Colors.md3.error_container
                    implicitHeight: errorCol.implicitHeight + 28

                    ColumnLayout {
                        id: errorCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            LsAvatar {
                                Layout.alignment: Qt.AlignTop
                                deviceType: LocalSendService.lastResult?.deviceType ?? ""
                                bg: Qt.alpha(Colors.md3.on_error_container, 0.14)
                                fg: Colors.md3.on_error_container
                                badge: "close"
                                badgeBg: Colors.md3.error
                                badgeFg: Colors.md3.on_error
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: LocalSendService.resultTitle(LocalSendService.lastResult) || Localization.t("localSend.transfer_failed")
                                    font.family: Config.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: Colors.md3.on_error_container
                                    wrapMode: Text.WordWrap
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: LocalSendService.resultDetail(LocalSendService.lastResult)
                                    font.family: Config.fontFamily
                                    font.pixelSize: 12
                                    opacity: 0.82
                                    color: Colors.md3.on_error_container
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Item { Layout.fillWidth: true }
                            LsTextButton {
                                text: Localization.t("localSendPopover.dismiss")
                                textColor: Colors.md3.on_error_container
                                onClicked: LocalSendService.dismissResult()
                            }
                            LsFilledButton {
                                visible: LocalSendService.canRetry
                                text: Localization.t("localSendPopover.retry")
                                icon: "restart"
                                bg: Colors.md3.error
                                fg: "#690005"
                                onClicked: LocalSendService.retryLastSend()
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.topMargin: 2
                    visible: root.showWaiting
                    radius: 16
                    color: Colors.md3.secondary_container
                    implicitHeight: waitRow.implicitHeight + 24

                    readonly property var waitInfo: LocalSendService.activeTransfer ?? LocalSendService.pendingSend
                    readonly property bool inbound: LocalSendService.activeTransfer?.direction === "recv"

                    RowLayout {
                        id: waitRow
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
                        spacing: 12

                        LsAvatar {
                            deviceType: parent.parent.waitInfo?.deviceType ?? ""
                            bg: Qt.alpha(Colors.md3.on_secondary_container, 0.14)
                            fg: Colors.md3.on_secondary_container
                            pulsing: root.showWaiting
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const w = waitRow.parent.waitInfo;
                                    return w?.peer ?? w?.targetName ?? "device";
                                }
                                font.family: Config.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: Colors.md3.on_secondary_container
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const w = waitRow.parent.waitInfo;
                                    if (!w)
                                        return "";
                                    const verb = waitRow.parent.inbound ? "waiting for files" : "waiting to accept";
                                    const n = w.total ?? w.fileCount ?? 0;
                                    const bytes = w.bytesTotal ?? w.totalBytes ?? 0;
                                    return verb + " · " + root.plural(n, "file") + (bytes ? " · " + root.humanSize(bytes) : "");
                                }
                                font.family: Config.fontFamily
                                font.pixelSize: 11
                                color: Colors.md3.on_secondary_container
                                opacity: 0.75
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: cancelWaitMa.containsMouse ? Qt.alpha(Colors.md3.on_secondary_container, 0.18) : Qt.alpha(Colors.md3.on_secondary_container, 0.1)
                            Behavior on color { ColorAnimation { duration: 100 } }
                            MaterialIcon { anchors.centerIn: parent; name: "close"; iconSize: 14; color: Colors.md3.on_secondary_container }
                            MouseArea {
                                id: cancelWaitMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LocalSendService.cancelAll()
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    Layout.topMargin: 2
                    visible: root.showTransfer
                    radius: 16
                    color: Colors.md3.surface_container_high
                    implicitHeight: sendCol.implicitHeight + 28

                    ColumnLayout {
                        id: sendCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                        spacing: 8

                        readonly property bool receiving: LocalSendService.receiving

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            LsAvatar {
                                deviceType: LocalSendService.activeTransfer?.deviceType ?? ""
                                bg: Colors.md3.surface_container_highest
                                fg: Colors.md3.primary
                                spinning: root.showTransfer
                                badge: sendCol.receiving ? "arrow-downward" : "arrow-upward"
                                badgeBg: Colors.md3.primary
                                badgeFg: Colors.md3.on_primary
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: LocalSendService.activeTransfer?.fileName ?? (sendCol.receiving ? Localization.t("localSend.receiving") : Localization.t("localSend.sending"))
                                    font.family: Config.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: Colors.md3.on_surface
                                    elide: Text.ElideMiddle
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        const t = LocalSendService.activeTransfer;
                                        if (!t)
                                            return "";
                                        const where = (sendCol.receiving ? "from " : "to ") + (t.peer ?? "device");
                                        const count = (t.total ?? 0) > 1 ? " · " + (Math.min((t.index ?? 0) + 1, t.total)) + " of " + t.total : "";
                                        const bytes = (t.bytesTotal ?? 0) > 0 ? " · " + root.humanSize(t.bytesDone ?? 0) + " / " + root.humanSize(t.bytesTotal) : "";
                                        return where + count + bytes;
                                    }
                                    font.family: Config.fontFamily
                                    font.pixelSize: 11
                                    color: Colors.md3.on_surface_variant
                                    elide: Text.ElideRight
                                }
                            }
                            Rectangle {
                                width: 28; height: 28; radius: 14
                                color: cancelOneMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high
                                Behavior on color { ColorAnimation { duration: 100 } }
                                MaterialIcon { anchors.centerIn: parent; name: "close"; iconSize: 14; color: Colors.md3.on_surface_variant }
                                MouseArea {
                                    id: cancelOneMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: LocalSendService.cancelAll()
                                }
                            }
                        }

                        Item {
                            id: progressTrack
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            implicitHeight: 6

                            readonly property real gap: 2

                            Rectangle {
                                id: progressFill
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                width: Math.max(0, (progressTrack.width - progressTrack.gap * 2) * LocalSendService.transferProgress)
                                height: parent.height
                                radius: height / 2
                                color: Colors.md3.primary
                                Behavior on width { NumberAnimation { duration: 200 } }
                            }

                            Rectangle {
                                anchors {
                                    left: progressFill.right
                                    leftMargin: progressTrack.gap * 2
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                }
                                height: parent.height
                                radius: height / 2
                                color: Colors.md3.surface_variant
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 2
                    Layout.bottomMargin: 10
                    visible: root.showDone
                    radius: 16
                    color: LocalSendService.resultIsOk ? Colors.md3.primary_container : Colors.md3.surface_container_high
                    implicitHeight: doneRow.implicitHeight + 24

                    readonly property color fgColor: LocalSendService.resultIsOk ? Colors.md3.on_primary_container : Colors.md3.on_surface

                    RowLayout {
                        id: doneRow
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
                        spacing: 10
                        LsAvatar {
                            deviceType: LocalSendService.lastResult?.deviceType ?? ""
                            bg: Qt.alpha(doneRow.parent.fgColor, 0.14)
                            fg: doneRow.parent.fgColor
                            badge: LocalSendService.resultIsOk ? "check" : "close"
                            badgeBg: LocalSendService.resultIsOk ? Colors.md3.primary : Colors.md3.outline
                            badgeFg: LocalSendService.resultIsOk ? Colors.md3.on_primary : Colors.md3.surface
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: LocalSendService.resultTitle(LocalSendService.lastResult)
                                font.family: Config.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: doneRow.parent.fgColor
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const r = LocalSendService.lastResult;
                                    if (!r)
                                        return "";
                                    if (r.kind === "sent")
                                        return "Sent " + root.plural(r.count ?? 0, "file");
                                    if (r.kind === "received")
                                        return "Received " + root.plural(r.count ?? 0, "file");
                                    return LocalSendService.resultDetail(r);
                                }
                                font.family: Config.fontFamily
                                font.pixelSize: 11
                                color: doneRow.parent.fgColor
                                opacity: 0.75
                                elide: Text.ElideRight
                            }
                        }
                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: dismissDoneMa.containsMouse ? Qt.alpha(doneRow.parent.fgColor, 0.14) : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }
                            MaterialIcon { anchors.centerIn: parent; name: "close"; iconSize: 14; color: doneRow.parent.fgColor }
                            MouseArea {
                                id: dismissDoneMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LocalSendService.dismissResult()
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 2
                    Layout.bottomMargin: 16
                    visible: root.showPin
                    radius: 16
                    color: Colors.md3.tertiary_container
                    implicitHeight: pinCol.implicitHeight + 28

                    onVisibleChanged: {
                        if (visible) {
                            pinField.text = "";
                            pinField.forceActiveFocus();
                        }
                    }

                    ColumnLayout {
                        id: pinCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            LsAvatar {
                                deviceType: LocalSendService.pinRequest?.deviceType ?? ""
                                bg: Qt.alpha(Colors.md3.on_tertiary_container, 0.14)
                                fg: Colors.md3.on_tertiary_container
                                badge: "password-2"
                                badgeBg: Colors.md3.tertiary
                                badgeFg: Colors.md3.on_tertiary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    const r = LocalSendService.pinRequest;
                                    const who = r?.targetName ?? "The recipient";
                                    return r?.badPin ? "Wrong PIN — try again" : who + " requires a PIN";
                                }
                                font.family: Config.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: Colors.md3.on_tertiary_container
                                wrapMode: Text.WordWrap
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.leftMargin: 46
                            implicitHeight: 34
                            radius: 10
                            color: Colors.md3.surface_container_high

                            TextInput {
                                id: pinField
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Config.fontMonospace
                                font.pixelSize: 14
                                color: Colors.md3.on_surface
                                inputMethodHints: Qt.ImhDigitsOnly
                                onAccepted: LocalSendService.submitPin(text)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Item { Layout.fillWidth: true }
                            LsTextButton {
                                text: Localization.t("localSendPopover.cancel")
                                textColor: Colors.md3.on_tertiary_container
                                onClicked: LocalSendService.cancelPinRequest()
                            }
                            LsFilledButton {
                                text: Localization.t("localSendPopover.send")
                                bg: Colors.md3.tertiary
                                fg: Colors.md3.on_tertiary
                                onClicked: LocalSendService.submitPin(pinField.text)
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.showPicker
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 20
                        Layout.rightMargin: 16
                        Layout.topMargin: 6
                        Layout.bottomMargin: 8

                        Text {
                            Layout.fillWidth: true
                            text: root.attached.length > 0
                                ? Localization.t("localSend.attached_summary")
                                    .arg(root.attached.length === 1 ? Localization.t("localSend.one_file") : Localization.t("localSend.files_count").arg(root.attached.length))
                                    .arg(root.humanSize(root.attached.reduce((a, f) => a + (f.size ?? 0), 0)))
                                : Localization.t("localSend.attached")
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Colors.md3.on_surface_variant
                        }

                        Rectangle {
                            id: folderBtn
                            readonly property bool expanded: root.attached.length === 0
                            implicitWidth: folderRow.implicitWidth + (expanded ? 20 : 12)
                            implicitHeight: 26
                            radius: 13
                            color: openFolderMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high
                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on implicitWidth {
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }
                            clip: true

                            Row {
                                id: folderRow
                                anchors.centerIn: parent
                                spacing: 5
                                MaterialIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "folder"
                                    iconSize: 14
                                    color: Colors.md3.on_surface_variant
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Localization.t("localSendPopover.downloads")
                                    font.family: Config.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Colors.md3.on_surface_variant
                                    opacity: folderBtn.expanded ? 1 : 0
                                    width: folderBtn.expanded ? implicitWidth : 0
                                    clip: true
                                    Behavior on opacity {
                                        NumberAnimation { duration: folderBtn.expanded ? 180 : 90 }
                                    }
                                    Behavior on width {
                                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                    }
                                }
                            }

                            MouseArea {
                                id: openFolderMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const dir = LocalSendService.localDownloadDir || (Quickshell.env("HOME") + "/Downloads/LocalSend");
                                    Qt.openUrlExternally("file://" + dir);
                                    if (root.controller)
                                        root.controller.close();
                                }
                            }
                        }

                        Item {
                            id: clearSlot
                            readonly property bool shown: root.attached.length > 0
                            implicitWidth: shown ? clearBtn.implicitWidth : 0
                            implicitHeight: 26
                            clip: true
                            Behavior on implicitWidth {
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }

                            LsTextButton {
                                id: clearBtn
                                anchors.verticalCenter: parent.verticalCenter
                                text: Localization.t("localSendPopover.clear")
                                textColor: Colors.md3.primary
                                opacity: clearSlot.shown ? 1 : 0
                                Behavior on opacity {
                                    NumberAnimation { duration: clearSlot.shown ? 180 : 90 }
                                }
                                onClicked: LocalSendService.clearAttached()
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        Layout.bottomMargin: 14
                        visible: root.attached.length === 0
                        radius: 16
                        border.width: 1.5
                        border.color: Colors.md3.outline_variant
                        color: dropMa.containsMouse ? Qt.alpha(Colors.md3.primary, 0.06) : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }
                        implicitHeight: 60

                        Text {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            text: Localization.t("localSendPopover.drop_files_here_or_click")
                            font.family: Config.fontFamily
                            font.pixelSize: 12
                            color: Colors.md3.on_surface_variant
                        }

                        MouseArea {
                            id: dropMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.controller) {
                                    root.controller.openFilePicker();
                                    root.controller.close();
                                }
                            }
                        }
                    }

                    Flickable {
                        id: chipsFlick
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        Layout.bottomMargin: 14
                        visible: root.attached.length > 0
                        implicitHeight: Math.min(chipFlow.implicitHeight, 74)
                        contentHeight: chipFlow.implicitHeight
                        contentWidth: width
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.VerticalFlick
                        ScrollFade { fade: 14 }

                        Flow {
                            id: chipFlow
                            width: chipsFlick.width
                            spacing: 8
                            topPadding: 6
                            rightPadding: 6

                            Repeater {
                                model: root.attached
                                delegate: LsChip {
                                    required property var modelData
                                    fileName: modelData.name ?? ""
                                    fileSize: modelData.size ?? 0
                                    onRemove: LocalSendService.removeAttached(modelData.path)
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: !Config.localsend.enabled
                    Layout.topMargin: 4
                    Layout.bottomMargin: 18
                    spacing: 10

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 44; height: 44
                        MaterialShape {
                            anchors.fill: parent
                            name: "cookie9"
                            shapeSize: 44
                            color: Colors.md3.surface_container_high
                        }
                        MaterialIcon {
                            anchors.centerIn: parent
                            name: "wifi-tethering"
                            iconSize: 18
                            color: Colors.md3.on_surface_variant
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Localization.t("localSendPopover.localsend_is_off")
                        font.family: Config.fontFamily
                        font.pixelSize: 13
                        color: Colors.md3.on_surface
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 30
                        Layout.rightMargin: 30
                        horizontalAlignment: Text.AlignHCenter
                        text: Localization.t("localSendPopover.flip_the_switch_above_to")
                        font.family: Config.fontFamily
                        font.pixelSize: 11
                        color: Colors.md3.on_surface_variant
                        wrapMode: Text.WordWrap
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.showPicker
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 20
                        Layout.rightMargin: 16
                        Layout.bottomMargin: 8
                        spacing: 8

                        MaterialIcon {
                            name: LocalSendService.reachable ? "check-circle" : "error"
                            iconSize: 14
                            color: LocalSendService.reachable ? Colors.md3.primary : Colors.md3.outline
                        }
                        Text {
                            text: Localization.t("localSend.nearby_devices_count").arg(root.devices.length)
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Colors.md3.on_surface_variant
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: (Config.localsend.alias ?? "").trim() || LocalSendService.localAlias || Localization.t("localSend.this_device")
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Colors.md3.on_surface_variant
                            elide: Text.ElideRight
                            Layout.maximumWidth: 140
                        }

                        Rectangle {
                            width: 32; height: 26; radius: 13
                            color: dtMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high
                            Behavior on color { ColorAnimation { duration: 100 } }
                            MaterialIcon {
                                anchors.centerIn: parent
                                name: LocalSendService.deviceTypeIcon(Config.localsend.deviceType ?? "desktop")
                                iconSize: 15
                                color: Colors.md3.on_surface_variant
                            }
                            MouseArea {
                                id: dtMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LocalSendService.cycleDeviceType()
                            }
                        }
                    }

                    Repeater {
                        model: root.devices
                        delegate: LsDeviceRow {
                            required property var modelData
                            Layout.fillWidth: true
                            deviceName: modelData.alias ?? modelData.name ?? "Unknown device"
                            deviceType: modelData.deviceType ?? modelData.type ?? ""
                            deviceMeta: modelData.ip ?? modelData.address ?? ""
                            armed: root.attached.length > 0 && !LocalSendService.activeTransfer && !LocalSendService.pendingSend
                            isFavorite: LocalSendService.isFavorite(modelData)
                            onActivated: LocalSendService.sendFiles(modelData, root.attached.map(f => f.path))
                            onFavoriteToggled: LocalSendService.toggleFavorite(modelData)
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: root.devices.length === 0
                        Layout.topMargin: 12
                        Layout.bottomMargin: 18
                        spacing: 10

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 44; height: 44
                            MaterialShape {
                                anchors.fill: parent
                                name: "cookie9"
                                shapeSize: 44
                                color: Colors.md3.surface_container_high
                            }
                            MaterialIcon {
                                anchors.centerIn: parent
                                name: LocalSendService.reachable ? "question-mark" : "wifi-tethering-error"
                                iconSize: 18
                                color: Colors.md3.on_surface_variant
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: LocalSendService.reachable ? Localization.t("localSendPopover.no_devices_nearby") : Localization.t("localSendPopover.localsend_unavailable")
                            font.family: Config.fontFamily
                            font.pixelSize: 13
                            color: Colors.md3.on_surface
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.leftMargin: 30
                            Layout.rightMargin: 30
                            horizontalAlignment: Text.AlignHCenter
                            text: LocalSendService.daemonMissing ? Localization.t("localSend.daemon_not_installed") : (!LocalSendService.reachable ? Localization.t("localSend.server_not_running_yet") : (!LocalSendService.multicastOk ? Localization.t("localSend.multicast_unavailable") : Localization.t("localSend.make_sure_open_on_other_device")))
                            font.family: Config.fontFamily
                            font.pixelSize: 11
                            color: Colors.md3.on_surface_variant
                            wrapMode: Text.WordWrap
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 20
                        Layout.rightMargin: 12
                        Layout.topMargin: 4
                        Layout.bottomMargin: 10
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: LocalSendService.localIp ? LocalSendService.localIp + ":" + LocalSendService.port : Localization.t("localSend.finding_address")
                            font.family: Config.fontMonospace
                            font.pixelSize: 10
                            color: Colors.md3.on_surface_variant
                            elide: Text.ElideRight
                        }
                        LsTextButton {
                            text: Localization.t("localSendPopover.scan")
                            icon: "restart"
                            onClicked: LocalSendService.scanNow()
                        }
                    }
                }
            }
        }
    }

    component LsTextButton: Rectangle {
        id: btn
        property string text: ""
        property string icon: ""
        property color textColor: Colors.md3.on_surface
        signal clicked

        implicitWidth: btnRow.implicitWidth + 16
        implicitHeight: 26
        radius: 13
        color: btnMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high
        Behavior on color { ColorAnimation { duration: 100 } }

        Row {
            id: btnRow
            anchors.centerIn: parent
            spacing: 5
            MaterialIcon {
                visible: btn.icon.length > 0
                anchors.verticalCenter: parent.verticalCenter
                name: btn.icon
                iconSize: 13
                color: btn.textColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: btn.text
                font.family: Config.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                color: btn.textColor
            }
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component LsFilledButton: Rectangle {
        id: fbtn
        property string text: ""
        property string icon: ""
        property color bg: Colors.md3.primary
        property color fg: Colors.md3.on_primary
        signal clicked

        implicitWidth: fbtnRow.implicitWidth + 26
        implicitHeight: 30
        radius: 15
        color: fbtnMa.containsMouse ? Qt.lighter(fbtn.bg, 1.08) : fbtn.bg

        Row {
            id: fbtnRow
            anchors.centerIn: parent
            spacing: 6
            MaterialIcon {
                visible: fbtn.icon.length > 0
                anchors.verticalCenter: parent.verticalCenter
                name: fbtn.icon
                iconSize: 13
                color: fbtn.fg
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: fbtn.text
                font.family: Config.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: fbtn.fg
            }
        }

        MouseArea {
            id: fbtnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: fbtn.clicked()
        }
    }

    component LsAvatar: Item {
        id: avatar
        property string deviceType: ""
        property color bg: Colors.md3.surface_container_high
        property color fg: Colors.md3.on_surface_variant
        property real size: 36
        property bool pulsing: false
        property bool spinning: false
        property string badge: ""
        property color badgeBg: Colors.md3.primary
        property color badgeFg: Colors.md3.on_primary

        implicitWidth: size
        implicitHeight: size

        onPulsingChanged: if (!pulsing)
            avatarShape.opacity = 1
        onSpinningChanged: if (!spinning)
            avatarShape.rotation = 0

        MaterialShape {
            id: avatarShape
            anchors.fill: parent
            name: "cookie9"
            shapeSize: avatar.size
            color: avatar.bg

            RotationAnimation on rotation {
                running: avatar.spinning
                from: 0
                to: 360
                duration: 20000
                loops: Animation.Infinite
            }
        }
        MaterialIcon {
            anchors.centerIn: parent
            name: LocalSendService.deviceTypeIcon(avatar.deviceType)
            iconSize: Math.round(avatar.size * 0.45)
            color: avatar.fg
        }
        Rectangle {
            visible: avatar.badge.length > 0
            width: Math.round(avatar.size * 0.44); height: width; radius: width / 2
            anchors { right: parent.right; bottom: parent.bottom }
            color: avatar.badgeBg
            MaterialIcon {
                anchors.centerIn: parent
                name: avatar.badge
                iconSize: Math.round(parent.width * 0.62)
                color: avatar.badgeFg
            }
        }
    }

    component LsChip: Rectangle {
        id: chip
        property string fileName: ""
        property real fileSize: 0
        signal remove

        implicitWidth: chipRow.implicitWidth + 20
        height: 34
        radius: 10
        color: chipMa.containsMouse ? Colors.md3.surface_container_highest : Colors.md3.surface_container_high
        Behavior on color { ColorAnimation { duration: 100 } }

        MouseArea {
            id: chipMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton)
                    chip.remove();
            }
        }

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                id: iconSlot
                width: 22; height: 22; radius: 6
                color: chipMa.containsMouse ? Colors.md3.error_container : Colors.md3.primary_container
                anchors.verticalCenter: parent.verticalCenter
                Behavior on color { ColorAnimation { duration: 100 } }

                MaterialIcon {
                    anchors.centerIn: parent
                    name: chipMa.containsMouse ? "close" : root.fileIconFor(chip.fileName)
                    iconSize: 13
                    color: chipMa.containsMouse ? Colors.md3.on_error_container : Colors.md3.on_primary_container
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: chip.remove()
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    id: chipName
                    text: chip.fileName
                    width: Math.min(96, implicitWidth)
                    elide: Text.ElideRight
                    font.family: Config.fontFamily
                    font.pixelSize: 12
                    color: Colors.md3.on_surface
                }
                Text {
                    text: root.humanSize(chip.fileSize)
                    font.family: Config.fontMonospace
                    font.pixelSize: 10
                    color: Colors.md3.on_surface_variant
                }
            }
        }
    }

    component LsDeviceRow: Item {
        id: devRow
        property string deviceName: ""
        property string deviceType: "desktop"
        property string deviceMeta: ""
        property bool armed: false
        property bool isFavorite: false
        signal activated
        signal favoriteToggled

        implicitHeight: 52

        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.topMargin: 2
            anchors.bottomMargin: 2
            radius: 16
            color: devRow.armed && devMa.containsMouse ? Colors.md3.secondary_container : Qt.alpha(Colors.md3.secondary_container, 0)
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        MouseArea {
            id: devMa
            anchors.fill: parent
            enabled: devRow.armed
            hoverEnabled: devRow.armed
            cursorShape: devRow.armed ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: devRow.activated()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 16
            spacing: 14

            Rectangle {
                width: 40; height: 40; radius: 12
                color: Colors.md3.secondary_container
                MaterialIcon {
                    anchors.centerIn: parent
                    name: LocalSendService.deviceTypeIcon(devRow.deviceType)
                    iconSize: 20
                    color: Colors.md3.on_secondary_container
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: devRow.deviceName
                    font.family: Config.fontFamily
                    font.pixelSize: 14
                    color: devRow.armed && devMa.containsMouse ? Colors.md3.on_secondary_container : Colors.md3.on_surface
                    elide: Text.ElideRight
                }
                Text {
                    text: (devRow.deviceType || Localization.t("localSend.unknown")) + (devRow.deviceMeta ? " · " + devRow.deviceMeta : "")
                    font.family: Config.fontFamily
                    font.pixelSize: 11
                    color: devRow.armed && devMa.containsMouse ? Qt.alpha(Colors.md3.on_secondary_container, 0.75) : Colors.md3.on_surface_variant
                }
            }

            Rectangle {
                width: 28; height: 28; radius: 14
                color: favMa.containsMouse ? Colors.md3.surface_container_highest : Qt.alpha(Colors.md3.surface_container_highest, 0)
                Behavior on color { ColorAnimation { duration: 100 } }
                MaterialIcon {
                    anchors.centerIn: parent
                    name: "star"
                    iconSize: 16
                    color: devRow.isFavorite ? Colors.md3.primary : Colors.md3.on_surface_variant
                    filled: devRow.isFavorite
                }
                MouseArea {
                    id: favMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: devRow.favoriteToggled()
                }
            }

            MaterialIcon {
                id: forwardIcon
                name: "arrow-forward"
                iconSize: 16
                color: Colors.md3.on_secondary_container

                readonly property bool shown: devRow.armed && devMa.containsMouse
                readonly property real fullWidth: iconSize
                opacity: shown ? 1 : 0
                Layout.preferredWidth: shown ? fullWidth : 0
                Layout.rightMargin: shown ? 4 : 0
                clip: true

                Behavior on Layout.preferredWidth {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
                Behavior on Layout.rightMargin {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    NumberAnimation { duration: forwardIcon.shown ? 160 : 90 }
                }
            }
        }
    }
}
