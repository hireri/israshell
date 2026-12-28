pragma ComponentBehavior: Bound
import QtQuick
import qs.style
import qs.components
import "../../services/skintone.js" as SkinTone

Item {
    id: root

    property var model
    property int skinToneIndex: 0
    property int current: -1
    readonly property int count: _built.emo.length
    readonly property real contentHeight: list.contentHeight + 8
    readonly property int columns: Math.max(1, Math.floor(width / 52))
    readonly property real _cellW: Math.floor((width - 8) / columns)

    property string _picked: ""
    readonly property string activeSection: {
        if (_picked !== "")
            return _picked;
        const y = list.contentY + 22;
        let id = "";
        for (const r of _built.rows) {
            if (r.header === undefined)
                continue;
            if (r.y > y)
                break;
            id = r.uid.slice(4);
        }
        return id;
    }

    signal itemActivated(var entry)

    readonly property var _built: {
        const rows = [], emo = [];
        let cur = null, y = 0;
        for (const e of root.model?.values ?? []) {
            if (e.type === "header") {
                rows.push({ header: e.label, uid: e.uid, y: y });
                y += 44;
                cur = null;
                continue;
            }
            if (!cur || cur.items.length >= root.columns) {
                cur = { items: [], start: emo.length, y: y };
                y += 44;
                rows.push(cur);
            }
            emo.push({ e: e, row: rows.length - 1, col: cur.items.length });
            cur.items.push(e);
        }
        return { rows: rows, emo: emo };
    }

    property int _wantCol: -1
    function _select(i, keepCol) {
        if (i < 0 || i >= count)
            return;
        _picked = "";
        if (keepCol !== true)
            _wantCol = -1;
        current = i;
        list.positionViewAtIndex(_built.emo[i].row, ListView.Contain);
    }
    function _vertical(dir, n) {
        if (current < 0)
            return;
        const rows = _built.rows;
        let r = _built.emo[current].row;
        const col = _wantCol >= 0 ? _wantCol : _built.emo[current].col;
        for (let k = 0; k < n; k++) {
            let r2 = r + dir;
            while (r2 >= 0 && r2 < rows.length && rows[r2].header !== undefined)
                r2 += dir;
            if (r2 < 0 || r2 >= rows.length)
                break;
            r = r2;
        }
        const row = rows[r];
        _select(row.start + Math.min(col, row.items.length - 1), true);
        _wantCol = col;
    }

    function resetToTop() {
        _picked = "";
        current = count > 0 ? 0 : -1;
        list.positionViewAtBeginning();
        Qt.callLater(cursor.snap);
    }
    function scrollToUid(uid) {
        const i = _built.rows.findIndex(r => r.uid === uid);
        if (i < 0)
            return;
        _picked = uid.slice(4);
        list.positionViewAtIndex(i, ListView.Beginning);
        if (_built.rows[i + 1]?.items)
            current = _built.rows[i + 1].start;
    }
    function moveUp() { _vertical(-1, 1); }
    function moveDown() { _vertical(1, 1); }
    function moveLeft() { _select(Math.max(0, current - 1)); }
    function moveRight() { _select(Math.min(count - 1, current + 1)); }
    function pageUp() { _vertical(-1, 4); }
    function pageDown() { _vertical(1, 4); }
    function activateCurrent() {
        const e = _built.emo[current]?.e;
        if (e)
            root.itemActivated(_tone(e));
    }

    function _tone(entry) {
        return Object.assign({}, entry, { emoji: SkinTone.applySkinTone(entry.emoji, root.skinToneIndex) });
    }

    Connections {
        target: root.model || null
        ignoreUnknownSignals: true
        function onValuesChanged() {
            Qt.callLater(root.resetToTop);
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: 4
        clip: true
        model: root._built.rows
        boundsBehavior: Flickable.DragAndOvershootBounds
        onMovementStarted: root._picked = ""
        ScrollFade { fade: 20 }

        Rectangle {
            id: cursor
            parent: list.contentItem
            z: -1

            property bool _ready: false
            readonly property var _p: root._built.emo[root.current] ?? null
            readonly property real _tx: (_p ? _p.col : 0) * root._cellW + 2
            readonly property real _ty: (_p ? root._built.rows[_p.row].y : 0) + 2
            function snap() {
                _ready = false;
                x = Qt.binding(() => cursor._tx);
                y = Qt.binding(() => cursor._ty);
                _ready = true;
            }

            x: _tx
            y: _ty
            width: root._cellW - 4
            height: 40
            radius: 14
            color: Colors.md3.secondary_container
            visible: _p !== null
            Component.onCompleted: snap()

            Behavior on x {
                enabled: cursor._ready
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on y {
                enabled: cursor._ready
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }
        }

        delegate: Item {
            id: row
            required property var modelData
            readonly property bool isHeader: modelData.header !== undefined
            width: list.width
            height: 44

            Text {
                visible: row.isHeader
                x: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                text: row.modelData.header ?? ""
                color: Colors.md3.primary
                font.pixelSize: 12
                font.family: Config.fontFamily
                font.weight: Font.Medium
            }

            Row {
                visible: !row.isHeader
                Repeater {
                    model: row.modelData.items ?? []
                    Item {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property int flat: row.modelData.start + index
                        width: root._cellW
                        height: 44

                        Text {
                            anchors.centerIn: parent
                            text: SkinTone.applySkinTone(cell.modelData.emoji ?? "", root.skinToneIndex)
                            font.pixelSize: 26
                            font.family: Config.fontFamily
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                root._wantCol = -1;
                                root.current = cell.flat;
                            }
                            onClicked: root.itemActivated(root._tone(cell.modelData))
                        }
                        Tooltip {
                            text: cell.modelData.name ?? ""
                        }
                    }
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.count === 0
        text: Localization.t("launcher.no_emoji_found")
        color: Colors.md3.on_surface_variant
        font.pixelSize: 14
        font.family: Config.fontFamily
    }
}
