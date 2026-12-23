.pragma library

const CATEGORIES = {
    layout: [
        "bar",
        "floatingDock",
        "launcher",
        "workspaces",
        "sysMonitor",
        "quicksettings",
        "quickSettingsTiles",
        "osdPosition",
        "osdFollowBar",
        "showBarWeather",
        "desktopClock",
        "clock",
        "clockPositions",
        "desktopWidgets",
        "desktopGrid",
        "lockscreen",
        "neko"
    ],
    wallpaper: [
        "background",
        "cava",
        "useAwww",
        "screensaver"
    ],
    theme: [
        "darkMode",
        "colorScheme",
        "sourceColorIndex",
        "fontFamily",
        "fontMonospace",
        "blurEffects",
        "blurOpacity",
        "desktopWidgetsBlur",
        "screenCorners",
        "tintIcons",
        "colorfulSidebar",
        "siteIcons",
        "genericLauncherIcon"
    ]
};

const PALETTE_KEYS = [
    "primary",
    "secondary",
    "tertiary",
    "surface",
    "surface_container",
    "surface_container_high",
    "on_surface",
    "outline"
];

const FALLBACK_DARK_PALETTE = {
    primary: "#a8c7fa",
    secondary: "#bdc7dc",
    tertiary: "#ddbce0",
    surface: "#111318",
    surface_container: "#1e2025",
    surface_container_high: "#282a2f",
    on_surface: "#e2e2e9",
    outline: "#8e9099"
};

const FALLBACK_LIGHT_PALETTE = {
    primary: "#3f5f90",
    secondary: "#565e71",
    tertiary: "#705574",
    surface: "#f9f9ff",
    surface_container: "#ededf4",
    surface_container_high: "#e7e8ee",
    on_surface: "#191c20",
    outline: "#74777f"
};

const _ASSIGNED_KEYS = (() => {
    const map = {};
    for (const cat of Object.keys(CATEGORIES)) {
        for (const k of CATEGORIES[cat])
            map[k] = cat;
    }
    return map;
})();

function _isPlainObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function _clone(v) {
    if (v === undefined)
        return undefined;
    return JSON.parse(JSON.stringify(v));
}

function _pad2(n) {
    return n < 10 ? "0" + n : String(n);
}

function _formatTimestamp(d) {
    const date = d || new Date();
    return date.getFullYear() + "-" +
        _pad2(date.getMonth() + 1) + "-" +
        _pad2(date.getDate()) + "_" +
        _pad2(date.getHours()) + "-" +
        _pad2(date.getMinutes()) + "-" +
        _pad2(date.getSeconds());
}

function slugifyFilename(name) {
    const cleaned = String(name || "")
        .trim()
        .toLowerCase()
        .replace(/[\s_]+/g, "-")
        .replace(/[^a-z0-9-]+/g, "")
        .replace(/-+/g, "-")
        .replace(/^-+|-+$/g, "")
        .slice(0, 64)
        .replace(/-+$/g, "");
    return cleaned || ("preset-" + _formatTimestamp());
}

function _formatLegacyName(filename) {
    const stem = String(filename || "")
        .replace(/^.*\//, "")
        .replace(/\.json$/i, "");
    if (!stem)
        return "Unnamed Preset";
    const m = /^preset-(\d{4}-\d{2}-\d{2})_(\d{2})-(\d{2})-(\d{2})$/.exec(stem);
    if (m)
        return "Preset " + m[1] + " " + m[2] + ":" + m[3] + ":" + m[4];
    return stem;
}

function _fallbackPalette(darkMode) {
    return Object.assign({}, darkMode === false ? FALLBACK_LIGHT_PALETTE : FALLBACK_DARK_PALETTE);
}

function _isValidColor(val) {
    if (typeof val !== "string")
        return false;
    const s = val.trim().toLowerCase();
    return s.length > 0 && s !== "transparent";
}

function _extractPalette(rawPalette, darkMode, fillMissing) {
    if (!_isPlainObject(rawPalette))
        return fillMissing ? _fallbackPalette(darkMode) : null;

    const base = _fallbackPalette(darkMode);
    const out = {};
    let hasAny = false;
    for (const k of PALETTE_KEYS) {
        if (_isValidColor(rawPalette[k])) {
            out[k] = String(rawPalette[k]).trim();
            hasAny = true;
        } else {
            out[k] = base[k];
        }
    }
    if (!hasAny && !fillMissing)
        return null;
    return out;
}

function _buildPreview(config, wallPreview, wallPath, metaPalette) {
    const cfg = _isPlainObject(config) ? config : {};
    const darkMode = cfg.darkMode !== undefined ? Boolean(cfg.darkMode) : true;
    const bar = _isPlainObject(cfg.bar) ? cfg.bar : {};
    const dock = _isPlainObject(cfg.floatingDock) ? cfg.floatingDock : {};
    const clock = _isPlainObject(cfg.clock) ? cfg.clock : {};
    const cava = _isPlainObject(cfg.cava) ? cfg.cava : {};

    let centerCount = 0;
    if (Array.isArray(bar.center))
        centerCount = bar.center.length;
    else if (_isPlainObject(bar.center) && Array.isArray(bar.center.items))
        centerCount = bar.center.items.length;

    return {
        darkMode: darkMode,
        colorScheme: typeof cfg.colorScheme === "string" && cfg.colorScheme ? cfg.colorScheme : "scheme-tonal-spot",
        palette: _extractPalette(metaPalette, darkMode, true),
        wallpaper: wallPreview || wallPath || "",
        bar: {
            mode: bar.mode !== undefined ? bar.mode : 0,
            position: bar.position !== undefined ? bar.position : 0,
            transparency: bar.transparency !== undefined ? bar.transparency : 1,
            transparentPills: Boolean(bar.transparentPills),
            outline: bar.outline !== undefined ? bar.outline : 1,
            meltPanels: bar.meltPanels !== undefined ? Boolean(bar.meltPanels) : true,
            frameThickness: bar.frameThickness !== undefined ? Number(bar.frameThickness) : 8,
            leftCount: Array.isArray(bar.left) ? bar.left.length : 0,
            centerCount: centerCount,
            rightCount: Array.isArray(bar.right) ? bar.right.length : 0
        },
        dock: {
            enabled: Boolean(dock.enabled),
            edge: dock.edge !== undefined ? dock.edge : 1,
            iconSize: dock.iconSize !== undefined ? dock.iconSize : 32,
            melt: dock.melt !== undefined ? Number(dock.melt) : 0,
            showLauncher: dock.showLauncher !== undefined ? Boolean(dock.showLauncher) : true,
            showTrash: Boolean(dock.showTrash),
            showMusicPlayer: Boolean(dock.showMusicPlayer)
        },
        clock: {
            enabled: cfg.desktopClock !== undefined ? Boolean(cfg.desktopClock) : true,
            layout: typeof clock.layout === "string" && clock.layout ? clock.layout : "digital"
        },
        cava: {
            enabled: Boolean(cava.enabled),
            position: cava.position !== undefined ? cava.position : 1
        },
        widgetCount: Array.isArray(cfg.desktopWidgets) ? cfg.desktopWidgets.length : 0,
        screenCorners: cfg.screenCorners !== undefined ? Boolean(cfg.screenCorners) : true,
        blurEffects: Boolean(cfg.blurEffects),
        blurOpacity: cfg.blurOpacity !== undefined ? Number(cfg.blurOpacity) : 1
    };
}

function parsePreset(rawJson, fileInfo) {
    let data = rawJson;
    if (typeof rawJson === "string") {
        try {
            data = JSON.parse(rawJson);
        } catch (e) {
            return null;
        }
    }
    if (!_isPlainObject(data))
        return null;

    const info = _isPlainObject(fileInfo) ? fileInfo : {};
    const path = typeof info.path === "string" ? info.path : "";
    const fileName = typeof info.name === "string" ? info.name : (path ? path.replace(/^.*\//, "") : "");
    const mtime = Number(info.mtime) || 0;
    const mtimeIso = mtime > 0 ? new Date(mtime * 1000).toISOString() : "";

    const isV2 = data._presetVersion === 2 && _isPlainObject(data.config);
    const meta = isV2 && _isPlainObject(data.meta) ? data.meta : {};
    const config = isV2 ? _clone(data.config) : _clone(data);
    const isLegacy = !isV2;

    const rawName = isV2 && typeof meta.name === "string" ? meta.name.trim() : "";
    const name = rawName || _formatLegacyName(fileName || path);
    const wallpaper = isV2 && typeof meta.wallpaper === "string" ? meta.wallpaper : "";
    const wallpaperPreview = isV2 && typeof meta.wallpaperPreview === "string" ? meta.wallpaperPreview : "";
    const palette = isV2 ? _extractPalette(meta.palette, config.darkMode !== false, false) : null;

    const createdAt = (isV2 && meta.createdAt) ? meta.createdAt : mtimeIso;
    const updatedAt = (isV2 && meta.updatedAt) ? meta.updatedAt : createdAt;

    const id = path || fileName || slugifyFilename(name);

    return {
        id: id,
        name: name,
        path: path,
        mtime: mtime,
        createdAt: createdAt,
        updatedAt: updatedAt,
        isLegacy: isLegacy,
        wallpaper: wallpaper,
        wallpaperPreview: wallpaperPreview,
        hasWallpaper: wallpaper.length > 0,
        wallExists: Boolean(info.wallExists),
        palette: palette,
        preview: _buildPreview(config, wallpaperPreview, wallpaper, palette),
        config: config
    };
}

function buildPresetPayload(name, configData, wallInfo, md3Palette, existingMeta) {
    const cleanName = String(name || "").trim() || ("Preset " + _formatTimestamp());
    const cfg = _isPlainObject(configData) ? _clone(configData) : {};
    const wInfo = _isPlainObject(wallInfo)
        ? wallInfo
        : (typeof wallInfo === "string" ? { wallpaper: wallInfo, wallpaperPreview: "" } : {});
    const wallpaper = typeof wInfo.wallpaper === "string" ? wInfo.wallpaper : "";
    const wallpaperPreview = typeof wInfo.wallpaperPreview === "string" ? wInfo.wallpaperPreview : "";

    const now = new Date().toISOString();
    const prev = _isPlainObject(existingMeta) ? existingMeta : {};
    const createdAt = prev.createdAt ? prev.createdAt : now;
    const palette = _extractPalette(md3Palette, cfg.darkMode !== false, false);

    return {
        _presetVersion: 2,
        meta: {
            name: cleanName,
            createdAt: createdAt,
            updatedAt: now,
            wallpaper: wallpaper,
            wallpaperPreview: wallpaperPreview,
            palette: palette
        },
        config: cfg
    };
}

function buildConfigPatch(presetConfig, scopes) {
    if (!_isPlainObject(presetConfig))
        return {};

    const s = _isPlainObject(scopes)
        ? scopes
        : { layout: true, wallpaper: true, theme: true, preferences: false };

    const patch = {};
    for (const cat of ["layout", "wallpaper", "theme"]) {
        if (!s[cat])
            continue;
        for (const key of CATEGORIES[cat]) {
            if (key in presetConfig && presetConfig[key] !== undefined)
                patch[key] = _clone(presetConfig[key]);
        }
    }

    if (s.preferences) {
        for (const key of Object.keys(presetConfig)) {
            if (!_ASSIGNED_KEYS[key] && presetConfig[key] !== undefined)
                patch[key] = _clone(presetConfig[key]);
        }
    }

    return patch;
}
