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
    property var _activeBaseline: null

    readonly property bool activeModified: {
        const _rev = Config.revision;
        const _w = WallpaperService.currentWall;
        const _d = WallpaperService.isDark;
        const _s = WallpaperService.currentScheme;
        const _i = WallpaperService.currentSourceIndex;
        if (!root.activePresetPath || !root._activeBaseline)
            return false;
        const b = root._activeBaseline;
        const scopes = b.scopes;
        if (scopes.wallpaper && String(_w || "") !== String(b.wallpaper || ""))
            return true;
        if (scopes.theme) {
            if (b.darkMode !== undefined && Boolean(_d) !== Boolean(b.darkMode))
                return true;
            if (b.colorScheme !== undefined && String(_s || "") !== String(b.colorScheme || ""))
                return true;
            if (b.sourceColorIndex !== undefined && Number(_i) !== Number(b.sourceColorIndex))
                return true;
        }
        const curPatch = PresetUtils.buildConfigPatch(_snapshotCurrentConfig(), scopes);
        delete curPatch.darkMode;
        delete curPatch.colorScheme;
        delete curPatch.sourceColorIndex;
        if (!(curPatch.clock && curPatch.clock.manualPos))
            delete curPatch.clockPositions;
        return JSON.stringify(curPatch) !== b.configJson;
    }

    function _makeBaseline(configObj, scopes, wall, darkMode, colorScheme, sourceColorIndex) {
        const patch = PresetUtils.buildConfigPatch(configObj || {}, scopes);
        delete patch.darkMode;
        delete patch.colorScheme;
        delete patch.sourceColorIndex;
        if (!(patch.clock && patch.clock.manualPos))
            delete patch.clockPositions;
        return {
            scopes: scopes,
            configJson: JSON.stringify(patch),
            wallpaper: wall || "",
            darkMode: darkMode,
            colorScheme: colorScheme,
            sourceColorIndex: sourceColorIndex
        };
    }

    property var _writeQueue: []
    property var _activeWrite: null
    property bool _writeHadSuccess: false
    property var _pendingApplyScopes: null

    readonly property string _listScript:
        "import json, os, sys\n" +
        "d = sys.argv[1]\n" +
        "os.makedirs(d, exist_ok=True)\n" +
        "out = []\n" +
        "for fn in os.listdir(d):\n" +
        "    if not fn.endswith('.json'): continue\n" +
        "    p = os.path.join(d, fn)\n" +
        "    if not os.path.isfile(p): continue\n" +
        "    try:\n" +
        "        st = os.stat(p)\n" +
        "        with open(p, 'r', encoding='utf-8') as f:\n" +
        "            raw = json.load(f)\n" +
        "        wall = ''\n" +
        "        if isinstance(raw, dict) and raw.get('_presetVersion') == 2:\n" +
        "            meta = raw.get('meta')\n" +
        "            if isinstance(meta, dict):\n" +
        "                wall = meta.get('wallpaper') or ''\n" +
        "        wall_exists = bool(wall and os.path.exists(wall))\n" +
        "        out.append({'path': p, 'name': fn, 'mtime': st.st_mtime, 'raw': raw, 'wallExists': wall_exists})\n" +
        "    except Exception:\n" +
        "        pass\n" +
        "out.sort(key=lambda x: x['mtime'], reverse=True)\n" +
        "print(json.dumps(out))\n"

    readonly property string _writeScript:
        "import json, os, sys\n" +
        "mode = sys.argv[1]\n" +
        "target = sys.argv[2]\n" +
        "stem = sys.argv[3] if len(sys.argv) > 3 else ''\n" +
        "raw_line = sys.stdin.readline()\n" +
        "data = json.loads(raw_line)\n" +
        "if mode == 'new':\n" +
        "    os.makedirs(target, exist_ok=True)\n" +
        "    dest = os.path.join(target, stem + '.json')\n" +
        "    n = 2\n" +
        "    while os.path.exists(dest):\n" +
        "        dest = os.path.join(target, f'{stem}-{n}.json')\n" +
        "        n += 1\n" +
        "else:\n" +
        "    os.makedirs(os.path.dirname(target) or '.', exist_ok=True)\n" +
        "    dest = target\n" +
        "tmp = dest + '.tmp.' + str(os.getpid())\n" +
        "with open(tmp, 'w', encoding='utf-8') as f:\n" +
        "    json.dump(data, f, indent=2, ensure_ascii=False)\n" +
        "    f.write('\\n')\n" +
        "os.replace(tmp, dest)\n" +
        "print(dest)\n"

    property int nowTick: 0
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.nowTick++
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
        for (let i = 0; i < root.entries.length; i++) {
            if (root.entries[i].path === path)
                return root.entries[i];
        }
        return null;
    }

    function _snapshotCurrentConfig() {
        const defs = Config.__defaults();
        const data = {};
        for (const key in defs)
            data[key] = Config[key];
        return JSON.parse(JSON.stringify(data));
    }

    function _snapshotMd3Palette() {
        const md3 = Colors.md3;
        if (!md3)
            return null;
        return {
            primary: String(md3.primary || ""),
            secondary: String(md3.secondary || ""),
            tertiary: String(md3.tertiary || ""),
            surface: String(md3.surface || ""),
            surface_container: String(md3.surface_container || ""),
            surface_container_high: String(md3.surface_container_high || ""),
            on_surface: String(md3.on_surface || ""),
            outline: String(md3.outline || "")
        };
    }

    function _serializeLine(obj) {
        return JSON.stringify(obj)
            .replace(/\u2028/g, "\\u2028")
            .replace(/\u2029/g, "\\u2029") + "\n";
    }

    function _enqueueWrite(cmd, payload, activeBaseline) {
        root.busy = true;
        root.statusMessage = "";
        root.statusIsError = false;
        root._writeQueue.push({
            cmd: cmd,
            stdinLine: _serializeLine(payload),
            activeBaseline: activeBaseline || null
        });
        _pumpWrites();
    }

    function _pumpWrites() {
        if (root._activeWrite !== null || root._writeQueue.length === 0)
            return;
        const job = root._writeQueue.shift();
        root._activeWrite = job;
        writeProc.command = job.cmd;
        writeProc.running = false;
        writeProc.running = true;
    }

    function refresh() {
        listProc.running = false;
        listProc.running = true;
    }

    function savePreset(name, includeWallpaper) {
        const trimmed = (name !== undefined && name !== null) ? String(name).trim() : "";
        const presetName = trimmed || ("Preset " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss"));
        const withWall = includeWallpaper !== false;
        const wallInfo = withWall
            ? {
                wallpaper: WallpaperService.currentWall || "",
                wallpaperPreview: WallpaperService.currentWallPreview || ""
            }
            : { wallpaper: "", wallpaperPreview: "" };

        const payload = PresetUtils.buildPresetPayload(
            presetName,
            _snapshotCurrentConfig(),
            wallInfo,
            _snapshotMd3Palette(),
            null
        );
        const stem = PresetUtils.slugifyFilename(presetName);
        const fullScopes = { layout: true, wallpaper: Boolean(wallInfo.wallpaper), theme: true, preferences: false };
        const baseline = root._makeBaseline(
            payload.config,
            fullScopes,
            wallInfo.wallpaper,
            WallpaperService.isDark,
            WallpaperService.currentScheme,
            WallpaperService.currentSourceIndex
        );
        _enqueueWrite(["python3", "-c", root._writeScript, "new", root.presetsDir, stem], payload, baseline);
    }

    function overwritePreset(path, name) {
        if (!path)
            return;
        const entry = _findEntry(path);
        const trimmed = (name !== undefined && name !== null) ? String(name).trim() : "";
        const targetName = trimmed || (entry ? entry.name : ("Preset " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss")));
        const existingMeta = entry ? { createdAt: entry.createdAt } : null;
        const wallInfo = {
            wallpaper: WallpaperService.currentWall || "",
            wallpaperPreview: WallpaperService.currentWallPreview || ""
        };
        const payload = PresetUtils.buildPresetPayload(
            targetName,
            _snapshotCurrentConfig(),
            wallInfo,
            _snapshotMd3Palette(),
            existingMeta
        );
        _enqueueWrite(["python3", "-c", root._writeScript, "overwrite", path], payload);
        root.activePresetPath = path;
        const fullScopes = { layout: true, wallpaper: Boolean(wallInfo.wallpaper), theme: true, preferences: false };
        root._activeBaseline = root._makeBaseline(
            payload.config,
            fullScopes,
            wallInfo.wallpaper,
            WallpaperService.isDark,
            WallpaperService.currentScheme,
            WallpaperService.currentSourceIndex
        );
    }

    function renamePreset(path, newName) {
        const trimmed = (newName !== undefined && newName !== null) ? String(newName).trim() : "";
        if (!path || !trimmed)
            return;
        const entry = _findEntry(path);
        if (!entry)
            return;
        const payload = PresetUtils.buildPresetPayload(
            trimmed,
            entry.config,
            { wallpaper: entry.wallpaper, wallpaperPreview: entry.wallpaperPreview },
            entry.palette,
            { createdAt: entry.createdAt }
        );
        _enqueueWrite(["python3", "-c", root._writeScript, "overwrite", path], payload);
    }

    function duplicatePreset(path) {
        if (!path)
            return;
        const entry = _findEntry(path);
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
        const stem = PresetUtils.slugifyFilename(copyName);
        _enqueueWrite(["python3", "-c", root._writeScript, "new", root.presetsDir, stem], payload);
    }

    function deletePreset(path) {
        if (!path)
            return;
        if (root.activePresetPath === path) {
            root.activePresetPath = "";
            root._activeBaseline = null;
        }
        deleteProc.command = ["rm", "-f", path];
        deleteProc.running = false;
        deleteProc.running = true;
    }

    function _normalizeScopes(scopes) {
        if (!scopes)
            return { layout: true, wallpaper: true, theme: true, preferences: false };
        return {
            layout: Boolean(scopes.layout),
            wallpaper: Boolean(scopes.wallpaper),
            theme: Boolean(scopes.theme),
            preferences: Boolean(scopes.preferences)
        };
    }

    function _applyEntry(entry, scopes) {
        const effectiveScopes = _normalizeScopes(scopes);

        root.lastAppliedBackup = {
            config: _snapshotCurrentConfig(),
            wallpaper: WallpaperService.currentWall || "",
            darkMode: WallpaperService.isDark,
            colorScheme: WallpaperService.currentScheme,
            sourceColorIndex: WallpaperService.currentSourceIndex,
            presetName: entry.name,
            previousActivePath: root.activePresetPath,
            previousBaseline: root._activeBaseline
        };
        root.activePresetPath = entry.path || "";

        const patch = PresetUtils.buildConfigPatch(entry.config, effectiveScopes);
        const applyAppearance = effectiveScopes.wallpaper || effectiveScopes.theme;

        let themeDark = undefined;
        let themeScheme = undefined;
        let themeSourceIdx = undefined;

        if (effectiveScopes.theme) {
            if ("darkMode" in patch) {
                themeDark = patch.darkMode;
                delete patch.darkMode;
            }
            if ("colorScheme" in patch) {
                themeScheme = patch.colorScheme;
                delete patch.colorScheme;
            }
            if ("sourceColorIndex" in patch) {
                themeSourceIdx = patch.sourceColorIndex;
                delete patch.sourceColorIndex;
            }
        }

        const targetWall = (effectiveScopes.wallpaper && entry.wallpaper && entry.wallExists)
            ? entry.wallpaper
            : (WallpaperService.currentWall || "");

        if (Object.keys(patch).length > 0) {
            if (applyAppearance)
                WallpaperService._suppressClockPosition = true;
            try {
                Config.update(patch);
            } finally {
                if (applyAppearance)
                    WallpaperService._suppressClockPosition = false;
            }
        }

        root._activeBaseline = root._makeBaseline(
            _snapshotCurrentConfig(),
            effectiveScopes,
            targetWall,
            themeDark !== undefined ? themeDark : WallpaperService.isDark,
            themeScheme !== undefined ? themeScheme : WallpaperService.currentScheme,
            themeSourceIdx !== undefined ? themeSourceIdx : WallpaperService.currentSourceIndex
        );

        if (applyAppearance) {
            const applyWall = (effectiveScopes.wallpaper && entry.wallpaper && entry.wallExists)
                ? entry.wallpaper
                : "";
            WallpaperService.applyPresetAppearance(applyWall, themeDark, themeScheme, themeSourceIdx);
        }
    }

    function applyPreset(path, scopes) {
        root.statusMessage = "";
        root.statusIsError = false;
        if (!path)
            return;
        const entry = _findEntry(path);
        if (entry) {
            _applyEntry(entry, scopes);
            return;
        }
        root._pendingApplyScopes = scopes || null;
        readFileView.path = "";
        readFileView.path = path;
    }

    function dismissRevert() {
        root.lastAppliedBackup = null;
    }

    function revertLastApply() {
        if (!root.lastAppliedBackup)
            return;
        const backup = root.lastAppliedBackup;
        root.lastAppliedBackup = null;
        root.activePresetPath = backup.previousActivePath || "";
        root._activeBaseline = backup.previousBaseline || null;
        root.statusMessage = "";
        root.statusIsError = false;

        const restoreConfig = Object.assign({}, backup.config || {});
        delete restoreConfig.darkMode;
        delete restoreConfig.colorScheme;
        delete restoreConfig.sourceColorIndex;

        if (Object.keys(restoreConfig).length > 0) {
            WallpaperService._suppressClockPosition = true;
            try {
                Config.update(restoreConfig);
            } finally {
                WallpaperService._suppressClockPosition = false;
            }
        }

        WallpaperService.applyPresetAppearance(
            backup.wallpaper || "",
            backup.darkMode,
            backup.colorScheme,
            backup.sourceColorIndex
        );
    }

    property var _pendingSavedBaseline: null

    Process {
        id: writeProc
        stdinEnabled: true
        running: false
        stdout: StdioCollector {
            id: writeStdout
            onStreamFinished: {
                const p = String(text || "").trim();
                if (p && root._pendingSavedBaseline) {
                    root.activePresetPath = p;
                    root._activeBaseline = root._pendingSavedBaseline;
                    root._pendingSavedBaseline = null;
                }
            }
        }
        onStarted: {
            if (root._activeWrite && root._activeWrite.stdinLine !== undefined)
                writeProc.write(root._activeWrite.stdinLine);
        }
        onExited: (code, _) => {
            const finishedJob = root._activeWrite;
            root._activeWrite = null;
            if (code === 0) {
                root._writeHadSuccess = true;
                if (finishedJob && finishedJob.activeBaseline) {
                    const writtenPath = String(writeStdout.text || "").trim();
                    if (writtenPath) {
                        root.activePresetPath = writtenPath;
                        root._activeBaseline = finishedJob.activeBaseline;
                        root._pendingSavedBaseline = null;
                    } else {
                        root._pendingSavedBaseline = finishedJob.activeBaseline;
                    }
                }
            } else {
                root._pendingSavedBaseline = null;
                root.statusMessage = Localization.t("configPresetService.save_failed_exit").arg(code);
                root.statusIsError = true;
            }
            if (root._writeQueue.length > 0) {
                root._pumpWrites();
            } else {
                root.busy = false;
                if (root._writeHadSuccess) {
                    root._writeHadSuccess = false;
                    root.refresh();
                }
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
        command: ["python3", "-c", root._listScript, root.presetsDir]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const items = JSON.parse(text || "[]");
                    const list = [];
                    for (let i = 0; i < items.length; i++) {
                        const item = items[i];
                        const entry = PresetUtils.parsePreset(item.raw, {
                            path: item.path,
                            name: item.name,
                            mtime: item.mtime,
                            wallExists: item.wallExists
                        });
                        if (entry)
                            list.push(entry);
                    }
                    list.sort((a, b) => b.mtime - a.mtime);
                    root.entries = list;
                } catch (e) {
                    console.log("[ConfigPresetService] list parse error:", e);
                }
            }
        }
    }

    FileView {
        id: readFileView
        path: ""
        blockLoading: true
        onLoaded: {
            if (readFileView.path === "")
                return;
            const scopes = root._pendingApplyScopes;
            root._pendingApplyScopes = null;
            try {
                const fileName = readFileView.path.replace(/^.*\//, "");
                const entry = PresetUtils.parsePreset(readFileView.text(), {
                    path: readFileView.path,
                    name: fileName,
                    mtime: 0,
                    wallExists: false
                });
                if (!entry)
                    throw new Error("Invalid preset JSON");
                root._applyEntry(entry, scopes);
            } catch (e) {
                root.statusMessage = Localization.t("configPresetService.apply_failed_could_not_parse");
                root.statusIsError = true;
                console.log("[ConfigPresetService] apply parse error:", e);
            }
        }
        onLoadFailed: error => {
            root._pendingApplyScopes = null;
            root.statusMessage = Localization.t("configPresetService.could_not_read_preset_file");
            root.statusIsError = true;
            console.log("[ConfigPresetService] apply load error:", error);
        }
    }

    Component.onCompleted: refresh()
}
