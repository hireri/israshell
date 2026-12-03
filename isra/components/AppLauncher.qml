import Quickshell
import Quickshell.Io
import QtQuick
import qs.services
import qs.style
import "../services/fuzzy.js" as Fuzzy
import "../services/calc.js" as Calc

Scope {
    id: root

    readonly property bool isLauncher: true
    readonly property string panelType: "launcher"
    property bool isOpen: false
    property bool _opening: false
    property var _targetScreen: null
    property string _pendingPrefix: ""
    signal retargeted

    onIsOpenChanged: isOpen ? PanelService.opened(root, root._targetScreen) : PanelService.closed(root)

    function _findFocusedScreen() {
        const hm = CompositorService.focusedMonitor;
        if (!hm)
            return Quickshell.screens[0] ?? null;
        for (const s of Quickshell.screens) {
            if (s.name === hm.name)
                return s;
        }
        return Quickshell.screens[0] ?? null;
    }

    property string _query: ""

    readonly property bool _sortAlpha: !Config.launcher.sections
    readonly property bool docked: Config.launcher.docked

    property var _usage: ({})
    readonly property int _frequentCount: 22

    property var _byName: []
    property var _byCategory: []

    function _cmp(a, b) {
        return a < b ? -1 : a > b ? 1 : 0;
    }

    function _syncApps() {
        const key = d => d.name.toLowerCase();
        const all = DesktopEntries.applications.values.map(d => ({
                    d: d,
                    n: key(d),
                    c: d.categories?.[0] ?? "\uffff"
                }));
        root._byName = all.slice().sort((a, b) => _cmp(a.n, b.n)).map(x => x.d);
        root._byCategory = all.slice().sort((a, b) => _cmp(a.c, b.c) || _cmp(a.n, b.n)).map(x => x.d);
    }

    Timer {
        id: syncTimer
        interval: 150
        onTriggered: root._syncApps()
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            syncTimer.restart();
        }
    }
    Component.onCompleted: {
        root._syncApps();
        root._reloadClipboard();
    }

    readonly property var frequentApps: {
        const usage = root._usage;
        return root._byName.filter(d => (usage[d.id] ?? 0) > 0).sort((a, b) => usage[b.id] - usage[a.id]).slice(0, root._frequentCount);
    }

    FileView {
        id: usageFile
        path: Config.configDir + "/launcher_usage.json"
        watchChanges: false
        blockLoading: true
        printErrors: false
        Component.onCompleted: root._loadUsage()
    }

    function _loadUsage() {
        try {
            const u = JSON.parse(usageFile.text());
            root._usage = (u && typeof u === "object") ? u : {};
        } catch (e) {
            root._usage = {};
        }
    }

    function _recordLaunch(id) {
        const u = Object.assign({}, root._usage);
        u[id] = (u[id] ?? 0) + 1;
        root._usage = u;
        usageFile.setText(JSON.stringify(u));
    }

    readonly property string mode: {
        const q = _query;
        if (q.startsWith(";"))
            return "clipboard";
        if (q.startsWith(":"))
            return "emoji";
        if (_detectLang(q) !== "")
            return "translate";
        return "apps";
    }

    readonly property string modeQuery: {
        if (mode === "clipboard" || mode === "emoji")
            return _query.slice(1).replace(/^\s+/, "");
        if (mode === "translate") {
            const sp = _query.indexOf(" ");
            return sp === -1 ? "" : _query.slice(sp + 1);
        }
        return _query;
    }

    readonly property string translateTarget: _detectLang(_query)

    readonly property string widgetType: {
        if (mode === "translate")
            return "translate";
        if (mode !== "apps")
            return "";
        const q = _query.trim();
        if (q === "")
            return "";

        if (/^#[0-9a-fA-F]{3,8}$/.test(q))
            return "color";
        if (/^(?:rgb|hsl|oklch)\s*\(/.test(q))
            return "color";

        if (/^\d{9,11}$/.test(q))
            return "timestamp";
        if (/^(?:(?:days?|weeks?|months?|years?|hours?|minutes?)\s+(?:until|since|to|from)\s+|time\s+(?:since|until)\s+|how\s+long\s+(?:until|since|ago)\b|in\s+\d+\s+(?:day|days|week|weeks|month|months|year|years|hour|hours|minute|minutes)\b|\d+\s+(?:day|days|week|weeks|month|months|year|years|hour|hours|minute|minutes)\s+ago\b)/i.test(q))
            return "timestamp";

        if (/^def(?:ine)?\s+\S+/i.test(q))
            return "define";

        if (/^whois\s+\S+/i.test(q))
            return "whois";
        if (/^ip\s+[\d.]/i.test(q))
            return "whois";

        if (/^kao(?:moji)?(?:\s|$)/i.test(q))
            return "kaomoji";

        if (/^(?:w|wolfram)\s+\S+/i.test(q))
            return "wolfram";

        if (Calc.classify(q))
            return "math";
        if (/^(?:pw|gen|pwgen)(?:\s|$)/i.test(q))
            return "password";
        if (/^(?:weather|temp)(?:\s|$)/i.test(q))
            return "weather";
        return "";
    }

    readonly property string widgetQuery: {
        const q = _query.trim();
        const defM = /^def(?:ine)?\s+(.+)$/i.exec(q);
        if (defM)
            return defM[1].trim();
        const whoisM = /^(?:whois|ip)\s+(.+)$/i.exec(q);
        if (whoisM)
            return whoisM[1].trim();
        const kaoM = /^kao(?:moji)?(?:\s+(.*))?$/i.exec(q);
        if (kaoM)
            return (kaoM[1] || "").trim();
        const weatherM = /^(?:weather|temp)(?:\s+(.*))?$/i.exec(q);
        if (weatherM)
            return (weatherM[1] || "").trim();
        const wolframM = /^(?:w|wolfram)\s+(.+)$/i.exec(q);
        if (wolframM)
            return wolframM[1].trim();
        return q;
    }

    readonly property var _langMap: ({
            "en": "en",
            "english": "en",
            "de": "de",
            "german": "de",
            "deutsch": "de",
            "fr": "fr",
            "french": "fr",
            "it": "it",
            "italian": "it",
            "es": "es",
            "spanish": "es",
            "pt": "pt",
            "portuguese": "pt",
            "ru": "ru",
            "russian": "ru",
            "ja": "ja",
            "japanese": "ja",
            "zh": "zh",
            "chinese": "zh",
            "ko": "ko",
            "korean": "ko",
            "ar": "ar",
            "arabic": "ar",
            "nl": "nl",
            "dutch": "nl",
            "pl": "pl",
            "polish": "pl",
            "tr": "tr",
            "turkish": "tr",
            "sv": "sv",
            "swedish": "sv",
            "no": "no",
            "norwegian": "no",
            "da": "da",
            "danish": "da",
            "fi": "fi",
            "finnish": "fi"
        })

    function _detectLang(q) {
        const parts = q.trim().split(/\s+/);
        if (parts.length < 2)
            return "";
        const first = parts[0].toLowerCase();
        if (!(first in _langMap))
            return "";
        if (first.length <= 2 && parts.slice(1).join(" ").trim().length < 3)
            return "";
        return _langMap[first];
    }

    readonly property var _searchNameBand: ({ exact: 1000, startsWith: 900, includes: 800, fuzzy: 700 })
    readonly property var _searchGenericBand: ({ exact: 600, startsWith: 600, includes: 550, fuzzy: 500, indexPenalty: 0 })
    readonly property var _searchKeywordBand: ({ exact: 450, startsWith: 400, includes: 380, fuzzy: 350, fuzzyLenPenalty: 0 })
    readonly property var _searchCommentBand: ({ includes: 300, lenPenalty: 0.1, indexPenalty: 0 })
    readonly property var _searchCategoryBand: ({ exact: 200, startsWith: 180, includes: 160 })

    function _scoreApp(app, q) {
        const fields = [{
                    text: (app.name || "").toLowerCase(),
                    band: root._searchNameBand
                }, {
                    text: (app.genericName || "").toLowerCase(),
                    band: root._searchGenericBand
                }];

        const keywords = app.keywords || [];
        for (let i = 0; i < keywords.length; i++)
            fields.push({
                text: keywords[i].toLowerCase(),
                band: root._searchKeywordBand
            });

        fields.push({
            text: (app.comment || "").toLowerCase(),
            band: root._searchCommentBand
        });

        const categories = app.categories || [];
        for (let i = 0; i < categories.length; i++)
            fields.push({
                text: categories[i].toLowerCase(),
                band: root._searchCategoryBand
            });

        for (let i = 0; i < fields.length; i++) {
            const score = Fuzzy.scoreText(q, fields[i].text, fields[i].band);
            if (score !== undefined)
                return { matched: true, score: score };
        }

        return { matched: false, score: 0 };
    }

    property var _emojiData: []
    property bool _emojiLoaded: false

    readonly property var emojiCategories: [
        { id: "smileys_emotion", icon: "😀", name: "Smileys & Emotion", short: "Smileys" },
        { id: "people_body", icon: "🧑", name: "People & Body", short: "People" },
        { id: "animals_nature", icon: "🐻", name: "Animals & Nature", short: "Nature" },
        { id: "food_drink", icon: "🍔", name: "Food & Drink", short: "Food" },
        { id: "activities", icon: "⚽", name: "Activities", short: "Activity" },
        { id: "travel_places", icon: "✈️", name: "Travel & Places", short: "Travel" },
        { id: "objects", icon: "💡", name: "Objects", short: "Objects" },
        { id: "symbols", icon: "🔣", name: "Symbols", short: "Symbols" },
        { id: "flags", icon: "🏁", name: "Flags", short: "Flags" }
    ]

    readonly property var frequentEmojis: {
        const u = root._usage;
        return Object.keys(u).filter(k => k.startsWith("e:") && u[k] > 0).sort((a, b) => u[b] - u[a]).slice(0, 8).map(k => k.slice(2));
    }

    Process {
        id: emojiLoader
        command: ["sh", "-c", "for f in $2; do sed \"s/^/$f\\t/\" \"$1/emojis_$f.csv\" 2>/dev/null; done", "sh", Quickshell.shellDir + "/components/emojis", root.emojiCategories.map(c => c.id).join(" ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const re = /^(\S+)\s+(.*?)\s*(?:<small>\(([^)]*)\)<\/small>)?\s*$/;
                const parsed = [];
                for (const line of this.text.split("\n")) {
                    const tab = line.indexOf("\t");
                    const rest = line.slice(tab + 1);
                    if (tab < 0 || !rest.trim())
                        continue;
                    const m = rest.match(re);
                    if (!m)
                        continue;
                    parsed.push({
                        emoji: m[1],
                        name: m[2].trim(),
                        cat: line.slice(0, tab),
                        keywords: m[3] ? m[3].split(",").map(k => k.trim().toLowerCase()) : []
                    });
                }
                root._emojiData = parsed;
                root._emojiLoaded = true;
            }
        }
    }

    property var _kaomojiData: []
    property bool _kaomojiLoaded: false

    function _splitCsvLine(line) {
        const fields = [];
        let cur = "";
        let inQuotes = false;
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (inQuotes) {
                if (c === "\"") {
                    if (line[i + 1] === "\"") {
                        cur += "\"";
                        i++;
                    } else {
                        inQuotes = false;
                    }
                } else {
                    cur += c;
                }
            } else if (c === "\"" && cur === "") {
                inQuotes = true;
            } else if (c === ",") {
                fields.push(cur);
                cur = "";
            } else {
                cur += c;
            }
        }
        fields.push(cur);
        return fields;
    }

    Process {
        id: kaomojiLoader
        command: ["cat", Quickshell.shellDir + "/components/emojis/kaomoji.csv"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = [];
                for (const rawLine of this.text.split("\n")) {
                    const line = rawLine.replace(/\r$/, "");
                    if (!line.trim())
                        continue;
                    const fields = root._splitCsvLine(line);
                    if (fields.length < 3)
                        continue;
                    const face = fields[0].trim();
                    if (face.toLowerCase() === "emoji")
                        continue;
                    const tagsStr = fields[fields.length - 1];
                    const tags = tagsStr.split("|").map(t => t.trim().toLowerCase()).filter(Boolean);
                    if (face === "" || tags.length === 0)
                        continue;
                    parsed.push({
                        face: face,
                        tags: tags
                    });
                }
                root._kaomojiData = parsed;
                root._kaomojiLoaded = true;
            }
        }
    }

    property var _clipEntries: []
    property bool _clipLoaded: false
    readonly property bool busy: (mode === "clipboard" && !_clipLoaded) || (mode === "emoji" && !_emojiLoaded)

    Process {
        id: clipLoader
        command: ["clipvault", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = [];
                for (const line of this.text.trim().split("\n")) {
                    if (!line.trim())
                        continue;
                    const tab = line.indexOf("\t");
                    if (tab === -1)
                        continue;
                    const id = line.slice(0, tab).trim();
                    const content = line.slice(tab + 1);
                    const trimmed = content.trim();
                    if (trimmed.startsWith("[[ binary data ")) {
                        const mm = /\s(\w+\/[\w.+-]+)/.exec(trimmed);
                        const meta = /\[\[ binary data (.*?)\s*\]\]/.exec(trimmed);
                        parsed.push({
                            id,
                            isImage: true,
                            content: "",
                            mime: mm ? mm[1] : "image/png",
                            meta: meta ? meta[1] : ""
                        });
                    } else {
                        parsed.push({
                            id,
                            isImage: false,
                            content: trimmed,
                            mime: "text/plain"
                        });
                    }
                }
                root._clipEntries = parsed;
                root._clipLoaded = true;
            }
        }
    }

    function _reloadClipboard() {
        if (!clipLoader.running)
            clipLoader.running = true;
    }

    function _preload() {
        _reloadClipboard();
        if (!root._emojiLoaded && !emojiLoader.running)
            emojiLoader.running = true;
    }

    onModeChanged: {
        if (mode === "clipboard")
            _reloadClipboard();
        if (mode === "emoji" && !root._emojiLoaded && !emojiLoader.running)
            emojiLoader.running = true;
    }

    onWidgetTypeChanged: {
        if (widgetType === "kaomoji" && !root._kaomojiLoaded)
            kaomojiLoader.running = true;
    }

    property alias unifiedModel: unifiedModel

    QtObject {
        id: unifiedModel
        readonly property var values: {
            const q = root.modeQuery.trim().toLowerCase();
            const mode = root.mode;

            if (mode === "apps" || mode === "translate") {

                if (q === "") {
                    const out = [];
                    const header = label => out.push({
                            type: "header",
                            uid: "hdr_" + label,
                            label: label
                        });
                    if (root._sortAlpha) {
                        for (const d of root._byName)
                            out.push({
                                type: "app",
                                uid: "app_" + d.id,
                                entry: d
                            });
                    } else {
                        let last = null;
                        for (const d of root._byCategory) {
                            const cat = d.categories?.[0] ?? Localization.t("launcher.section_other");
                            if (cat !== last)
                                header(cat);
                            last = cat;
                            out.push({
                                type: "app",
                                uid: "app_" + d.id,
                                entry: d
                            });
                        }
                    }
                    return out;
                }

                const scored = [];
                const all = root._byName;
                for (let i = 0; i < all.length; i++) {
                    const d = all[i];
                    const res = root._scoreApp(d, q);
                    if (res.matched) {
                        scored.push({
                            type: "app",
                            uid: "app_" + d.id,
                            entry: d,
                            _score: res.score + Math.min(root._usage[d.id] ?? 0, 25) * 2
                        });
                    }
                }

                return scored.sort((a, b) => {
                    if (Math.abs(a._score - b._score) < 0.0001) {
                        return a.entry.name.localeCompare(b.entry.name);
                    }
                    return b._score - a._score;
                });
            }

            if (mode === "clipboard") {
                const entries = root._clipEntries;
                const filtered = q === "" ? entries : entries.filter(e => e.isImage ? e.mime.includes(q) || "image".includes(q) : e.content.toLowerCase().includes(q));
                return filtered.slice(0, 200).map(e => Object.assign({
                        type: "clip",
                        uid: "clip_" + e.id
                    }, e));
            }

            if (mode === "emoji") {
                if (!root._emojiLoaded)
                    return [];
                const words = q === "" ? [] : q.split(/\s+/).filter(Boolean);
                if (words.length === 0) {
                    const out = [];
                    let last = null;
                    const freq = root.frequentEmojis;
                    if (freq.length > 0) {
                        out.push({ type: "header", uid: "hdr_frequent", label: Localization.t("launcher.section_frequent") });
                        for (const f of freq) {
                            const e = root._emojiData.find(x => x.emoji === f);
                            out.push(Object.assign({ type: "emoji", uid: "femoji_" + f, emoji: f, name: "" }, e));
                        }
                    }
                    for (const e of root._emojiData) {
                        if (e.cat !== last) {
                            last = e.cat;
                            out.push({ type: "header", uid: "hdr_" + e.cat, label: root.emojiCategories.find(c => c.id === e.cat)?.name ?? e.cat });
                        }
                        out.push(Object.assign({ type: "emoji", uid: "emoji_" + e.emoji }, e));
                    }
                    return out;
                }

                return root._emojiData.map(e => {
                    const name = e.name.toLowerCase();
                    const keyStr = e.keywords.join(" ");
                    if (!words.every(w => (name + " " + keyStr).includes(w)))
                        return null;

                    let score = 3;
                    if (name === q)
                        score = 0;
                    else if (name.startsWith(q))
                        score = 1;
                    else if (name.includes(q))
                        score = 2;

                    return Object.assign({
                        type: "emoji",
                        uid: "emoji_" + e.emoji,
                        _score: score
                    }, e);
                }).filter(Boolean).sort((a, b) => a._score - b._score || a.name.localeCompare(b.name));
            }

            return [];
        }
    }

    Process {
        id: launchProc
        running: false
    }
    Process {
        id: copyProc
        running: false
    }

    function copyToClipboard(text) {
        copyProc.command = ["wl-copy", "--", text];
        copyProc.running = true;
    }

    function deleteClip(id) {
        Quickshell.execDetached(["clipvault", "delete", id]);
        root._clipEntries = root._clipEntries.filter(e => e.id !== id);
    }
    Process {
        id: imgCopyProc
        running: false
    }

    function _handleActivation(entry) {
        if (entry.type === "app") {
            const e = entry.entry;
            const cwd = e.workingDirectory !== "" ? e.workingDirectory : Quickshell.env("HOME");

            let cmd;
            if (e.runInTerminal) {
                cmd = ["kitty", "-e", ...e.command];
            } else {
                cmd = e.command;
            }

            Quickshell.execDetached({
                command: cmd,
                workingDirectory: cwd
            });
            _recordLaunch(e.id);
            close();
        } else if (entry.type === "clip") {
            if (entry.isImage) {
                imgCopyProc.command = ["sh", "-c", "clipvault get \"$1\" | wl-copy --type \"$2\"", "sh", entry.id, entry.mime];
                imgCopyProc.running = true;
            } else {
                copyProc.command = ["sh", "-c", "clipvault get \"$1\" | wl-copy", "sh", entry.id];
                copyProc.running = true;
            }
            close();
        } else if (entry.type === "emoji") {
            copyProc.command = ["wl-copy", "--", entry.emoji];
            copyProc.running = true;
            _recordLaunch("e:" + entry.emoji);
            close();
        }
    }

    function open(prefix) {
        _preload();
        _targetScreen = _findFocusedScreen();
        _pendingPrefix = prefix;
        if (root.isOpen) {
            PanelService.opened(root, root._targetScreen);
            retargeted();
            return;
        }
        _opening = true;
        _query = prefix;
        isOpen = true;
        openGuard.restart();
    }

    function close() {
        if (!root.isOpen)
            return;
        isOpen = false;
    }

    Timer {
        id: openGuard
        interval: root.docked ? 450 : 280
        onTriggered: root._opening = false
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            if (root.isOpen && root._targetScreen === root._findFocusedScreen())
                root.close();
            else
                root.open("");
        }
        function openWith(prefix: string): void {
            const m = {
                ";": "clipboard",
                ":": "emoji"
            };
            if (root.isOpen && root.mode === (m[prefix] ?? "apps") && root._targetScreen === root._findFocusedScreen())
                root.close();
            else
                root.open(prefix);
        }
    }

}
