const assert = require("assert");
const fs = require("fs");
const path = require("path");

const src = fs
    .readFileSync(path.join(__dirname, "presetUtils.js"), "utf8")
    .replace(/^\.pragma library[^\n]*\n/, "");

const P = new Function(
    src +
        "; return { CATEGORIES, PALETTE_KEYS, parsePreset, buildPresetPayload, buildConfigPatch, pickChanged, slugifyFilename };"
)();

{
    const seen = new Set();
    for (const [cat, keys] of Object.entries(P.CATEGORIES)) {
        for (const k of keys) {
            assert(!seen.has(k), `duplicate key in ${cat}: ${k}`);
            seen.add(k);
        }
    }
}

{
    const unsafe = { powerMenu: [1], aiAssistant: { a: 1 }, voice: {}, language: "en" };
    assert.deepStrictEqual(P.buildConfigPatch(unsafe, { preferences: true }), { language: "en" });
    assert.deepStrictEqual(P.buildPresetPayload("x", unsafe, null, null, null).config, { language: "en" });
    assert.deepStrictEqual(P.pickChanged({ a: 1, b: { c: 2 } }, { a: 1, b: { c: 3 } }), { b: { c: 2 } });
}

{
    assert.strictEqual(P.slugifyFilename("Catppuccin Mocha"), "catppuccin-mocha");
    assert.strictEqual(P.slugifyFilename("  My__Cool/Preset!!  "), "my-coolpreset");
    assert.strictEqual(P.slugifyFilename("Minimal Dark (Copy)"), "minimal-dark-copy");
    assert.strictEqual(P.slugifyFilename("a---b___c"), "a-b-c");
    const emptySlug = P.slugifyFilename("   ///   ");
    assert(/^preset-\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}$/.test(emptySlug), `fallback slug: ${emptySlug}`);
    assert.strictEqual(P.slugifyFilename("a".repeat(100)).length, 64);
}

{
    const sampleCfg = {
        darkMode: false,
        colorScheme: "scheme-vibrant",
        sourceColorIndex: 2,
        bar: { mode: 2, position: 1, left: ["launcher"], center: { items: ["workspaces", "clock"] }, right: ["tray"] },
        sounds: { enabled: false }
    };
    const fullMd3 = {
        primary: "#112233",
        secondary: "#223344",
        tertiary: "#334455",
        surface: "#ffffff",
        surface_container: "#f0f0f0",
        surface_container_high: "#e0e0e0",
        on_surface: "#111111",
        outline: "#888888",
        error: "#ff0000",
        background: "#fafafa",
        on_primary: "#ffffff"
    };

    const payload = P.buildPresetPayload(
        "  Daylight Breeze  ",
        sampleCfg,
        { wallpaper: "/home/u/Pictures/sky.png", wallpaperPreview: "/tmp/prev.png" },
        fullMd3,
        { createdAt: "2026-01-01T00:00:00.000Z" }
    );

    assert.strictEqual(payload._presetVersion, 2);
    assert.strictEqual(payload.meta.name, "Daylight Breeze");
    assert.strictEqual(payload.meta.createdAt, "2026-01-01T00:00:00.000Z");
    assert.ok(payload.meta.updatedAt && payload.meta.updatedAt !== "2026-01-01T00:00:00.000Z");
    assert.strictEqual(payload.meta.wallpaper, "/home/u/Pictures/sky.png");
    assert.strictEqual(payload.meta.wallpaperPreview, "/tmp/prev.png");
    assert.deepStrictEqual(Object.keys(payload.meta.palette).sort(), [...P.PALETTE_KEYS].sort());
    assert.strictEqual(payload.meta.palette.error, undefined, "extra md3 tokens must not be snapshotted");
    assert.strictEqual(payload.meta.palette.primary, "#112233");
    assert.deepStrictEqual(payload.config, sampleCfg);

    const noPal = P.buildPresetPayload("NoPal", sampleCfg, null, { primary: "transparent", surface: "" });
    assert.strictEqual(noPal.meta.palette, null);
    assert.strictEqual(noPal.meta.wallpaper, "");
    assert.strictEqual(noPal.meta.wallpaperPreview, "");
}

{
    const v2 = {
        _presetVersion: 2,
        meta: {
            name: "Neon Night",
            createdAt: "2026-05-01T10:00:00.000Z",
            updatedAt: "2026-05-02T12:00:00.000Z",
            wallpaper: "/home/u/wall.mp4",
            wallpaperPreview: "/home/u/.cache/frame.png",
            palette: {
                primary: "#bb86fc",
                secondary: "#03dac6",
                tertiary: "#cf6679",
                surface: "#121212",
                surface_container: "#1e1e1e",
                surface_container_high: "#2c2c2c",
                on_surface: "#eeeeee",
                outline: "#777777"
            }
        },
        config: {
            darkMode: true,
            colorScheme: "scheme-expressive",
            bar: {
                mode: 2,
                position: 1,
                transparency: 2,
                transparentPills: true,
                outline: 0,
                left: ["a", "b"],
                center: { mode: "anchor", items: ["c"] },
                right: ["d", "e", "f"]
            },
            floatingDock: { enabled: true, edge: 2, iconSize: 40 },
            desktopClock: false,
            clock: { layout: "analog" },
            cava: { enabled: true, position: 0 },
            desktopWidgets: [{ id: "1" }, { id: "2" }],
            screenCorners: false,
            blurEffects: true
        }
    };

    const parsed = P.parsePreset(JSON.stringify(v2), {
        path: "/home/u/.config/israshell/presets/neon-night.json",
        name: "neon-night.json",
        mtime: 1700000000,
        wallExists: true
    });

    assert.strictEqual(parsed.id, "/home/u/.config/israshell/presets/neon-night.json");
    assert.strictEqual(parsed.name, "Neon Night");
    assert.strictEqual(parsed.isLegacy, false);
    assert.strictEqual(parsed.hasWallpaper, true);
    assert.strictEqual(parsed.wallExists, true);
    assert.strictEqual(parsed.wallpaper, "/home/u/wall.mp4");
    assert.strictEqual(parsed.wallpaperPreview, "/home/u/.cache/frame.png");
    assert.strictEqual(parsed.preview.wallpaper, "/home/u/.cache/frame.png");
    assert.strictEqual(parsed.preview.darkMode, true);
    assert.strictEqual(parsed.preview.palette.primary, "#bb86fc");
    assert.deepStrictEqual(parsed.preview.bar, {
        mode: 2,
        position: 1,
        transparency: 2,
        outline: 0,
        meltPanels: true,
        frameThickness: 8
    });
    assert.deepStrictEqual(parsed.preview.dock, {
        enabled: true,
        edge: 2,
        iconSize: 40,
        melt: 0,
        showLauncher: true,
        showTrash: false,
        showMusicPlayer: false
    });
    assert.deepStrictEqual(parsed.preview.clock, { enabled: false, layout: "analog" });
    assert.strictEqual(parsed.preview.widgetCount, 2);
    assert.strictEqual(parsed.preview.blurEffects, true);
    assert.strictEqual(parsed.preview.blurOpacity, 1);
}

{
    const legacyDark = {
        darkMode: true,
        colorScheme: "scheme-tonal-spot",
        bar: { mode: 0, left: ["x"], center: ["y", "z"], right: [] }
    };
    const p1 = P.parsePreset(legacyDark, {
        path: "/presets/preset-2026-04-01_14-05-09.json",
        name: "preset-2026-04-01_14-05-09.json",
        mtime: 1775052309
    });
    assert.strictEqual(p1.isLegacy, true);
    assert.strictEqual(p1.name, "Preset 2026-04-01 14:05:09");
    assert.strictEqual(p1.wallpaper, "");
    assert.strictEqual(p1.wallpaperPreview, "");
    assert.strictEqual(p1.hasWallpaper, false);
    assert.strictEqual(p1.palette, null);
    assert.strictEqual(p1.preview.darkMode, true);
    assert.ok(p1.preview.palette && p1.preview.palette.surface.startsWith("#"));

    const legacyLight = { darkMode: false };
    const p2 = P.parsePreset(legacyLight, { name: "custom-rice.json", mtime: 100 });
    assert.strictEqual(p2.name, "custom-rice");
    assert.strictEqual(p2.preview.darkMode, false);
    assert.notStrictEqual(p2.preview.palette.surface, p1.preview.palette.surface, "light vs dark fallback surface differ");

    assert.strictEqual(P.parsePreset("{bad json"), null);
    assert.strictEqual(P.parsePreset([1, 2, 3]), null);
    assert.strictEqual(P.parsePreset(null), null);
}

{
    const fullCfg = {
        bar: { mode: 4 },
        floatingDock: { enabled: true },
        desktopClock: false,
        background: { transitionType: "wipe" },
        cava: { enabled: true },
        useAwww: true,
        screensaver: { enabled: true },
        darkMode: false,
        colorScheme: "scheme-rainbow",
        sourceColorIndex: 3,
        blurEffects: true,
        sounds: { enabled: false },
        nightLight: { nightTemp: 3500 },
        pinnedApps: ["firefox"],
        customPref: 42
    };

    const layoutOnly = P.buildConfigPatch(fullCfg, { layout: true, wallpaper: false, theme: false, preferences: false });
    assert.deepStrictEqual(Object.keys(layoutOnly).sort(), ["bar", "desktopClock", "floatingDock"]);

    const wallOnly = P.buildConfigPatch(fullCfg, { layout: false, wallpaper: true, theme: false, preferences: false });
    assert.deepStrictEqual(Object.keys(wallOnly).sort(), ["background", "cava", "screensaver", "useAwww"]);

    const themeOnly = P.buildConfigPatch(fullCfg, { layout: false, wallpaper: false, theme: true, preferences: false });
    assert.deepStrictEqual(Object.keys(themeOnly).sort(), ["blurEffects", "colorScheme", "darkMode", "sourceColorIndex"]);

    const prefsOnly = P.buildConfigPatch(fullCfg, { layout: false, wallpaper: false, theme: false, preferences: true });
    assert.deepStrictEqual(Object.keys(prefsOnly).sort(), ["customPref", "nightLight", "pinnedApps", "sounds"]);

    const defPatch = P.buildConfigPatch(fullCfg);
    assert.strictEqual(defPatch.sounds, undefined);
    assert.strictEqual(defPatch.pinnedApps, undefined);
    assert.deepStrictEqual(defPatch.bar, { mode: 4 });
    assert.strictEqual(defPatch.useAwww, true);
    assert.strictEqual(defPatch.darkMode, false);

    defPatch.bar.mode = 99;
    assert.strictEqual(fullCfg.bar.mode, 4);
}

console.log("presetUtils ok");
