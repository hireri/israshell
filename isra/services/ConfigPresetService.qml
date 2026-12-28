pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import qs.services
import qs.style
import "presetUtils.js" as PresetUtils

Singleton {
    id: root

    property string presetsDir: Config.configDir + "/presets"
    property var entries: []
    property bool busy: false
    property string statusMessage: ""
    property bool statusIsError: false
    property var lastAppliedBackup: null
    readonly property bool canRevert: lastAppliedBackup !== null
    property string activePresetPath: ""
    property bool activeModified: false
    property var _activeBaseline: null
    property int nowTick: 0

    readonly property string _scriptPath: Quickshell.shellDir + "/scripts/presets.py"

    property string _writePayload: ""
    property var _pendingActive: null

    FileView {
        id: activeStateFile
        path: Config.configDir + "/active-preset.json"
        watchChanges: false
        blockLoading: true
        printErrors: false
        Component.onCompleted: root._loadActiveState()
    }

    function _loadActiveState() {
        try {
            const raw = activeStateFile.text().trim();
            if (!raw)
                return;
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed.path === "string" && parsed.path !== "" && parsed.baseline) {
                root.activePresetPath = parsed.path;
                root._activeBaseline = parsed.baseline;
                root._recomputeActiveModified();
            }
        } catch (e) {}
    }

    function _saveActiveState() {
        if (root.activePresetPath && root._activeBaseline) {
            activeStateFile.setText(JSON.stringify({
                path: root.activePresetPath,
                baseline: root._activeBaseline
            }));
        } else {
            activeStateFile.setText("{}");
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.nowTick++
    }

    Connections {
        target: Config
        function onUpdated() { root._recomputeActiveModified(); }
    }

    Connections {
        target: WallpaperService
        function onCurrentWallChanged() { root._recomputeActiveModified(); }
        function onIsDarkChanged() { root._recomputeActiveModified(); }
        function onCurrentSchemeChanged() { root._recomputeActiveModified(); }
        function onCurrentSourceIndexChanged() { root._recomputeActiveModified(); }
    }

    function _stripThemeKeys(obj) {
        delete obj.darkMode;
        delete obj.colorScheme;
        delete obj.sourceColorIndex;
        return obj;
    }

    function _comparableConfigJson(configObj, scopes) {
        const patch = _stripThemeKeys(PresetUtils.buildConfigPatch(configObj || {}, scopes));
        if (!(patch.clock && patch.clock.manualPos))
            delete patch.clockPositions;
        return JSON.stringify(patch);
    }

    function _makeBaseline(configObj, scopes, wall, darkMode, colorScheme, sourceColorIndex) {
        return {
            scopes: scopes,
            configJson: _comparableConfigJson(configObj, scopes),
            wallpaper: wall || "",
            darkMode: darkMode,
            colorScheme: colorScheme,
            sourceColorIndex: sourceColorIndex
        };
    }

    function _setActive(path, baseline) {
        root.activePresetPath = path || "";
        root._activeBaseline = baseline || null;
        root._saveActiveState();
        root._recomputeActiveModified();
    }

    function _recomputeActiveModified() {
        const b = root._activeBaseline;
        if (!root.activePresetPath || !b) {
            root.activeModified = false;
            return;
        }
        const scopes = b.scopes;
        if (scopes.wallpaper && String(WallpaperService.currentWall || "") !== String(b.wallpaper || "")) {
            root.activeModified = true;
            return;
        }
        if (scopes.theme) {
            if (b.darkMode !== undefined && Boolean(WallpaperService.isDark) !== Boolean(b.darkMode)) {
                root.activeModified = true;
                return;
            }
            if (b.colorScheme !== undefined && String(WallpaperService.currentScheme || "") !== String(b.colorScheme || "")) {
                root.activeModified = true;
                return;
            }
            if (b.sourceColorIndex !== undefined && Number(WallpaperService.currentSourceIndex) !== Number(b.sourceColorIndex)) {
                root.activeModified = true;
                return;
            }
        }
        root.activeModified = _comparableConfigJson(_currentConfigShallow(), scopes) !== b.configJson;
    }

    function relativeTime(epochSeconds) {
        const diff = Math.max(0, Date.now() / 1000 - epochSeconds);
        if (diff < 60)
            return Localization.t("configPresetService.just_now");
        if (diff < 3600)
            return Localization.t("configPresetService.minutes_ago").arg(Math.floor(diff / 60));
        if (diff < 86400)
            return Localization.t("configPresetService.hours_ago").arg(Math.floor(diff / 3600));
        if (diff < 2592000)
            return Localization.t("configPresetService.days_ago").arg(Math.floor(diff / 86400));
        return Localization.t("configPresetService.months_ago").arg(Math.floor(diff / 2592000));
    }

    function _findEntry(path) {
        return root.entries.find(e => e.path === path) || null;
    }

    function _uniquePath(stem) {
        const used = {};
        for (let i = 0; i < root.entries.length; i++)
            used[root.entries[i].path] = true;
        let dest = root.presetsDir + "/" + stem + ".json";
        for (let n = 2; used[dest]; n++)
            dest = root.presetsDir + "/" + stem + "-" + n + ".json";
        return dest;
    }

    function _currentConfigShallow() {
        const defs = Config.__defaults();
        const data = {};
        for (const key in defs)
            data[key] = Config[key];
        return data;
    }

    function _snapshotCurrentConfig() {
        return JSON.parse(JSON.stringify(_currentConfigShallow()));
    }

    function _snapshotMd3Palette() {
        const md3 = Colors.md3;
        if (!md3)
            return null;
        const out = {};
        for (const k of PresetUtils.PALETTE_KEYS)
            out[k] = String(md3[k] || "");
        return out;
    }

    function _writePreset(destPath, payload, activeBaseline) {
        if (root.busy)
            return;
        root.busy = true;
        root.statusMessage = "";
        root.statusIsError = false;
        root._writePayload = JSON.stringify(payload)
            .replace(/\u2028/g, "\\u2028")
            .replace(/\u2029/g, "\\u2029") + "\n";
        root._pendingActive = activeBaseline ? { path: destPath, baseline: activeBaseline } : null;
        writeProc.command = ["python3", root._scriptPath, "write", destPath];
        writeProc.running = false;
        writeProc.running = true;
    }

    function _currentWallInfo(includeWallpaper) {
        if (includeWallpaper === false)
            return { wallpaper: "", wallpaperPreview: "" };
        return {
            wallpaper: WallpaperService.currentWall || "",
            wallpaperPreview: WallpaperService.currentWallPreview || ""
        };
    }

    function _saveCurrentTo(destPath, name, includeWallpaper, existingMeta) {
        const wallInfo = _currentWallInfo(includeWallpaper);
        const payload = PresetUtils.buildPresetPayload(
            name,
            _snapshotCurrentConfig(),
            wallInfo,
            _snapshotMd3Palette(),
            existingMeta
        );
        const scopes = { layout: true, wallpaper: Boolean(wallInfo.wallpaper), theme: true, preferences: false };
        const baseline = _makeBaseline(
            payload.config,
            scopes,
            wallInfo.wallpaper,
            WallpaperService.isDark,
            WallpaperService.currentScheme,
            WallpaperService.currentSourceIndex
        );
        _writePreset(destPath, payload, baseline);
    }

    function refresh() {
        listProc.running = false;
        listProc.running = true;
    }

    function savePreset(name, includeWallpaper) {
        const trimmed = String(name ?? "").trim();
        const presetName = trimmed || ("Preset " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss"));
        const dest = _uniquePath(PresetUtils.slugifyFilename(presetName));
        _saveCurrentTo(dest, presetName, includeWallpaper, null);
    }

    function overwritePreset(path, name) {
        if (!path)
            return;
        const entry = _findEntry(path);
        const targetName = String(name ?? "").trim()
            || (entry ? entry.name : ("Preset " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss")));
        _saveCurrentTo(path, targetName, true, entry ? { createdAt: entry.createdAt } : null);
    }

    function renamePreset(path, newName) {
        const trimmed = String(newName ?? "").trim();
        const entry = path ? _findEntry(path) : null;
        if (!entry || !trimmed)
            return;
        const payload = PresetUtils.buildPresetPayload(
            trimmed,
            entry.config,
            { wallpaper: entry.wallpaper, wallpaperPreview: entry.wallpaperPreview },
            entry.palette,
            { createdAt: entry.createdAt }
        );
        _writePreset(path, payload, null);
    }

    function duplicatePreset(path) {
        const entry = path ? _findEntry(path) : null;
        if (!entry)
            return;
        const copyName = entry.name + " (Copy)";
        const payload = PresetUtils.buildPresetPayload(
            copyName,
            entry.config,
            { wallpaper: entry.wallpaper, wallpaperPreview: entry.wallpaperPreview },
            entry.palette,
            null
        );
        _writePreset(_uniquePath(PresetUtils.slugifyFilename(copyName)), payload, null);
    }

    function deletePreset(path) {
        if (!path)
            return;
        if (root.activePresetPath === path)
            _setActive("", null);
        deleteProc.command = ["rm", "-f", path];
        deleteProc.running = false;
        deleteProc.running = true;
    }

    function applyPreset(path, scopes) {
        root.statusMessage = "";
        root.statusIsError = false;
        const entry = path ? _findEntry(path) : null;
        if (!entry)
            return;

        const effectiveScopes = scopes
            ? {
                layout: Boolean(scopes.layout),
                wallpaper: Boolean(scopes.wallpaper),
                theme: Boolean(scopes.theme),
                preferences: Boolean(scopes.preferences)
            }
            : { layout: true, wallpaper: true, theme: true, preferences: false };

        root.lastAppliedBackup = null;
        const before = {
            config: _snapshotCurrentConfig(),
            wallpaper: WallpaperService.currentWall || "",
            darkMode: WallpaperService.isDark,
            colorScheme: WallpaperService.currentScheme,
            sourceColorIndex: WallpaperService.currentSourceIndex,
            presetName: entry.name,
            previousActivePath: root.activePresetPath,
            previousBaseline: root._activeBaseline
        };

        const patch = PresetUtils.buildConfigPatch(entry.config, effectiveScopes);
        const applyAppearance = effectiveScopes.wallpaper || effectiveScopes.theme;

        const themeDark = effectiveScopes.theme && "darkMode" in patch ? patch.darkMode : undefined;
        const themeScheme = effectiveScopes.theme && "colorScheme" in patch ? patch.colorScheme : undefined;
        const themeSourceIdx = effectiveScopes.theme && "sourceColorIndex" in patch ? patch.sourceColorIndex : undefined;
        if (effectiveScopes.theme)
            _stripThemeKeys(patch);

        const applyWall = (effectiveScopes.wallpaper && entry.wallpaper && entry.wallExists) ? entry.wallpaper : "";
        const targetWall = applyWall || (WallpaperService.currentWall || "");

        if (applyAppearance)
            WallpaperService.applyPresetAppearance(applyWall, themeDark, themeScheme, themeSourceIdx, patch);
        else if (Object.keys(patch).length > 0)
            Config.update(patch);

        root.lastAppliedBackup = {
            config: PresetUtils.pickChanged(before.config, _snapshotCurrentConfig()),
            wallpaper: before.wallpaper !== targetWall ? before.wallpaper : "",
            darkMode: before.darkMode !== WallpaperService.isDark ? before.darkMode : undefined,
            colorScheme: before.colorScheme !== WallpaperService.currentScheme ? before.colorScheme : undefined,
            sourceColorIndex: before.sourceColorIndex !== WallpaperService.currentSourceIndex ? before.sourceColorIndex : undefined,
            presetName: before.presetName,
            previousActivePath: before.previousActivePath,
            previousBaseline: before.previousBaseline
        };

        _setActive(
            entry.path,
            _makeBaseline(
                _snapshotCurrentConfig(),
                effectiveScopes,
                targetWall,
                themeDark !== undefined ? themeDark : WallpaperService.isDark,
                themeScheme !== undefined ? themeScheme : WallpaperService.currentScheme,
                themeSourceIdx !== undefined ? themeSourceIdx : WallpaperService.currentSourceIndex
            )
        );
    }

    function dismissRevert() {
        root.lastAppliedBackup = null;
    }

    function revertLastApply() {
        const backup = root.lastAppliedBackup;
        if (!backup)
            return;
        root.lastAppliedBackup = null;
        root.statusMessage = "";
        root.statusIsError = false;

        const restoreConfig = _stripThemeKeys(Object.assign({}, backup.config || {}));

        WallpaperService.applyPresetAppearance(
            backup.wallpaper || "",
            backup.darkMode,
            backup.colorScheme,
            backup.sourceColorIndex,
            restoreConfig
        );
        _setActive(backup.previousActivePath, backup.previousBaseline);
    }

    Process {
        id: writeProc
        stdinEnabled: true
        running: false
        onStarted: writeProc.write(root._writePayload)
        onExited: (code, _) => {
            const pending = root._pendingActive;
            root._pendingActive = null;
            root.busy = false;
            if (code === 0) {
                if (pending)
                    root._setActive(pending.path, pending.baseline);
                root.refresh();
            } else {
                root.statusMessage = Localization.t("configPresetService.save_failed_exit").arg(code);
                root.statusIsError = true;
            }
        }
    }

    Process {
        id: deleteProc
        running: false
        onExited: (code, _) => {
            if (code === 0)
                root.refresh();
        }
    }

    Process {
        id: listProc
        command: ["python3", root._scriptPath, "list", root.presetsDir]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const items = JSON.parse(text || "[]");
                    const list = [];
                    for (let i = 0; i < items.length; i++) {
                        const item = items[i];
                        const entry = PresetUtils.parsePreset(item.raw, item);
                        if (entry)
                            list.push(entry);
                    }
                    list.sort((a, b) => b.mtime - a.mtime);
                    root.entries = list;
                    if (root.activePresetPath !== "" && !list.some(e => e.path === root.activePresetPath))
                        root._setActive("", null);
                    else
                        root._recomputeActiveModified();
                } catch (e) {
                    console.log("[ConfigPresetService] list parse error:", e);
                }
            }
        }
    }

    Component.onCompleted: refresh()
}
