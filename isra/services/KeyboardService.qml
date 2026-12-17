pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.services
import qs.style

Singleton {
    id: root

    readonly property string backend: SystemInfo.compositor
    readonly property bool supported: root.backend === "hyprland" || root.backend === "niri"

    property var layouts: []
    property int activeIndex: -1
    property string activeKeymap: ""
    property int lastDirection: 1
    property var _keymapCache: ({})

    readonly property bool available: root.supported && root.layouts.length > 0
    readonly property bool hasMultipleLayouts: root.available && root.layouts.length > 1
    readonly property string activeId: {
        const entry = root.layouts[root.activeIndex];
        return entry ? entry.id : "";
    }
    readonly property string activeLabel: {
        if (root.activeKeymap !== "")
            return root.activeKeymap;
        const entry = root.layouts[root.activeIndex];
        if (!entry)
            return "";
        return root._keymapCache[entry.id] || entry.label || entry.id;
    }
    readonly property string code: {
        const entry = root.layouts[root.activeIndex];
        if (entry)
            return root.shortCode(entry);
        return root.activeKeymap === "" ? "" : root.activeKeymap.slice(0, 2).toUpperCase();
    }
    readonly property string nextCode: {
        if (!root.hasMultipleLayouts)
            return "";
        const nextEntry = root.layouts[(root.activeIndex + 1) % root.layouts.length];
        return nextEntry ? root.shortCode(nextEntry) : "";
    }

    function shortCode(entry: var): string {
        const raw = String(entry?.id ?? entry?.label ?? "").trim();
        if (raw === "")
            return "";
        const paren = raw.match(/\(([A-Za-z0-9]{2,3})\)/);
        if (paren)
            return paren[1].toUpperCase();
        const token = raw.split(/[\s(/_-]+/)[0] || raw;
        return token.slice(0, token.length <= 3 ? token.length : 2).toUpperCase();
    }

    function displayName(entry: var, index: int): string {
        if (!entry)
            return "";
        if (index === root.activeIndex && root.activeKeymap !== "")
            return root.activeKeymap;
        return root._keymapCache[entry.id] || entry.label || entry.id;
    }

    function _rememberKeymap(id: string, keymap: string): void {
        if (!id || !keymap || root._keymapCache[id] === keymap)
            return;
        const next = Object.assign({}, root._keymapCache);
        next[id] = keymap;
        root._keymapCache = next;
    }

    function _inferDirection(fromIndex: int, toIndex: int, count: int): int {
        if (fromIndex < 0 || toIndex < 0 || fromIndex === toIndex || count <= 1)
            return root.lastDirection;
        if (fromIndex === count - 1 && toIndex === 0)
            return 1;
        if (fromIndex === 0 && toIndex === count - 1)
            return -1;
        return toIndex > fromIndex ? 1 : -1;
    }

    Component.onCompleted: {
        if (root.backend === "niri")
            niriEventStream.running = true;
        root.refresh();
    }

    function refresh(): void {
        if (root.backend === "hyprland") {
            if (!hyprDevices.running) {
                hyprDevices.running = false;
                hyprDevices.running = true;
            }
        } else if (root.backend === "niri") {
            if (!niriLayouts.running) {
                niriLayouts.running = false;
                niriLayouts.running = true;
            }
        }
    }

    function select(index: int): void {
        root._select(index, 0);
    }

    function _select(index: int, direction: int): void {
        if (!root.supported || index < 0 || index >= root.layouts.length)
            return;
        const prev = root.activeIndex;
        if (direction === 1 || direction === -1)
            root.lastDirection = direction;
        else
            root.lastDirection = root._inferDirection(prev, index, root.layouts.length);
        root.activeIndex = index;
        const entry = root.layouts[index];
        root.activeKeymap = entry ? (root._keymapCache[entry.id] || "") : "";
        if (root.backend === "hyprland")
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(index)]);
        else if (root.backend === "niri")
            Quickshell.execDetached(["niri", "msg", "action", "switch-layout", String(index)]);
        root._scheduleRefresh();
    }

    function selectById(id: string): bool {
        const lower = String(id).toLowerCase();
        for (let i = 0; i < root.layouts.length; i++) {
            if (String(root.layouts[i].id).toLowerCase() === lower) {
                root._select(i, 0);
                return true;
            }
        }
        const asIndex = parseInt(id, 10);
        if (!isNaN(asIndex) && String(asIndex) === String(id).trim() && asIndex >= 0 && asIndex < root.layouts.length) {
            root._select(asIndex, 0);
            return true;
        }
        return false;
    }

    function next(): void {
        if (!root.hasMultipleLayouts)
            return;
        root._select((root.activeIndex + 1) % root.layouts.length, 1);
    }

    function previous(): void {
        if (!root.hasMultipleLayouts)
            return;
        root._select((root.activeIndex - 1 + root.layouts.length) % root.layouts.length, -1);
    }

    function _scheduleRefresh(): void {
        refreshDebounce.restart();
    }

    Timer {
        id: refreshDebounce
        interval: 120
        onTriggered: root.refresh()
    }

    function _normalizeNames(names: var): var {
        if (!Array.isArray(names))
            return [];
        const out = [];
        for (const n of names) {
            const id = typeof n === "string" ? n : (n?.name ?? n?.id ?? "");
            if (id !== "")
                out.push({ id: String(id), label: String(n?.label ?? id) });
        }
        return out;
    }

    function _applyHyprland(text: string): void {
        let parsed;
        try {
            parsed = JSON.parse(text);
        } catch (e) {
            console.warn("[KeyboardService] couldn't parse hyprctl devices:", e);
            return;
        }
        const keyboards = Array.isArray(parsed.keyboards) ? parsed.keyboards : [];
        const kb = keyboards.find(k => k.main === true)
            || keyboards.find(k => String(k.layout ?? "") !== "")
            || keyboards[0];
        if (!kb)
            return;

        const codes = String(kb.layout ?? "").split(",").map(s => s.trim()).filter(s => s.length > 0);
        const nextLayouts = codes.map(id => ({ id: id, label: id }));
        let idx = Number(kb.active_layout_index);
        if (!Number.isInteger(idx) || idx < 0 || idx >= Math.max(codes.length, 1))
            idx = 0;

        const nextIdx = nextLayouts.length > 0 ? idx : -1;
        if (root.activeIndex >= 0 && nextIdx >= 0 && root.activeIndex !== nextIdx)
            root.lastDirection = root._inferDirection(root.activeIndex, nextIdx, nextLayouts.length);

        const km = String(kb.active_keymap ?? "");
        if (nextIdx >= 0 && km !== "")
            root._rememberKeymap(nextLayouts[nextIdx].id, km);

        root.layouts = nextLayouts;
        root.activeIndex = nextIdx;
        root.activeKeymap = km;
    }

    function _applyNiri(text: string): void {
        let parsed;
        try {
            parsed = JSON.parse(text);
        } catch (e) {
            console.warn("[KeyboardService] couldn't parse niri keyboard layouts:", e);
            return;
        }
        const names = parsed?.names ?? parsed?.layouts ?? (Array.isArray(parsed) ? parsed : []);
        const nextLayouts = root._normalizeNames(names);
        let idx = Number(parsed?.current_idx ?? parsed?.current_index ?? parsed?.currentIndex ?? 0);
        if (!Number.isInteger(idx) || idx < 0 || idx >= Math.max(nextLayouts.length, 1))
            idx = 0;

        const nextIdx = nextLayouts.length > 0 ? idx : -1;
        if (root.activeIndex >= 0 && nextIdx >= 0 && root.activeIndex !== nextIdx)
            root.lastDirection = root._inferDirection(root.activeIndex, nextIdx, nextLayouts.length);

        root.layouts = nextLayouts;
        root.activeIndex = nextIdx;
        root.activeKeymap = nextIdx >= 0 ? (nextLayouts[nextIdx]?.label ?? "") : "";
    }

    Process {
        id: hyprDevices
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: root._applyHyprland(text)
        }
    }

    Process {
        id: niriLayouts
        command: ["niri", "msg", "-j", "keyboard-layouts"]
        stdout: StdioCollector {
            onStreamFinished: root._applyNiri(text)
        }
    }

    Process {
        id: niriEventStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                let parsed;
                try {
                    parsed = JSON.parse(line);
                } catch (e) {
                    return;
                }
                const key = Object.keys(parsed)[0];
                const data = parsed[key];
                if (key === "KeyboardLayoutsChanged") {
                    const layouts = data?.keyboard_layouts ?? data;
                    const nextLayouts = root._normalizeNames(layouts?.names ?? layouts?.layouts ?? []);
                    if (nextLayouts.length > 0) {
                        const idx = Number(layouts?.current_idx ?? 0);
                        const nextIdx = Number.isInteger(idx) && idx >= 0 && idx < nextLayouts.length ? idx : 0;
                        if (root.activeIndex >= 0 && root.activeIndex !== nextIdx)
                            root.lastDirection = root._inferDirection(root.activeIndex, nextIdx, nextLayouts.length);
                        root.layouts = nextLayouts;
                        root.activeIndex = nextIdx;
                        root.activeKeymap = nextLayouts[nextIdx]?.label ?? "";
                    }
                } else if (key === "KeyboardLayoutSwitched") {
                    const idx = Number(data?.idx);
                    if (Number.isInteger(idx) && idx >= 0 && idx < root.layouts.length) {
                        if (root.activeIndex >= 0 && root.activeIndex !== idx)
                            root.lastDirection = root._inferDirection(root.activeIndex, idx, root.layouts.length);
                        root.activeIndex = idx;
                        root.activeKeymap = root.layouts[idx]?.label ?? "";
                    }
                }
            }
        }
    }

    Connections {
        target: Hyprland
        enabled: root.backend === "hyprland"
        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded") {
                const comma = event.name === "activelayout" ? event.data.indexOf(",") : -1;
                if (comma >= 0)
                    root.activeKeymap = event.data.substring(comma + 1);
                root._scheduleRefresh();
            }
        }
    }

    function statusJson(): string {
        return JSON.stringify({
            backend: root.backend,
            supported: root.supported,
            layouts: root.layouts,
            activeIndex: root.activeIndex,
            activeId: root.activeId,
            activeLabel: root.activeLabel,
            code: root.code
        });
    }
}
