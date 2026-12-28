pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.style
import qs.services

Singleton {
    id: root

    Component {
        id: procComponent
        Process {
            stdout: StdioCollector {}
            stderr: StdioCollector {}
        }
    }

    readonly property int _maxContentChars: 16000
    readonly property string _scriptPath: Quickshell.shellDir + "/scripts/web-search.py"
    function _ok(data, summary) { return { ok: true, data: data, summary: summary }; }
    function _err(error, summary) { return { ok: false, error: error, summary: summary || "error" }; }

    function _clampInt(val, fallback, lo, hi) {
        const n = val !== undefined && val !== null ? Number(val) : NaN;
        return Number.isFinite(n) ? Math.max(lo, Math.min(hi, Math.round(n))) : fallback;
    }

    function _shortHost(url) {
        const raw = String(url ?? "").trim();
        const m = /^https?:\/\/(?:www\.)?([^\/?#]+)/i.exec(raw);
        return m ? ("Read " + m[1]) : ("Read " + raw);
    }

    readonly property var _registry: ({
        web_search: {
            group: "webSearch", async: true, icon: "search",
            desc: "Search the web for current information and return matching titles, URLs, and snippets.",
            params: {
                query: { type: "string", description: "Search query string." },
                limit: { type: "integer", description: "Maximum number of results (1-10, default 5)." },
                read: { type: "integer", description: "Also return the page text of this many top results (0-3, default 0). Use instead of calling fetch_url on them." }
            },
            required: ["query"],
            label: a => 'Search "' + (a.query ?? "") + '"'
        },
        fetch_url: {
            group: "webSearch", async: true, icon: "earth",
            desc: "Fetch a web page by HTTP/HTTPS URL and extract its readable text content.",
            params: { url: { type: "string", description: "The http:// or https:// URL to fetch." } },
            required: ["url"],
            label: a => root._shortHost(a.url)
        },

        get_system_status: {
            group: "systemInfo", icon: "memory",
            desc: "Get distro, compositor, kernel, uptime, CPU/GPU/memory, battery, audio volume/mute, brightness, night light, caffeine, game mode, and power profile.",
            label: () => "System status",
            run: () => {
                const data = {
                    distro: SystemInfo.distroName,
                    compositor: SystemInfo.compositor,
                    session: SystemInfo.session,
                    kernel: SystemInfo.kernel,
                    uptime: SystemInfo.uptime,
                    cpu: SystemInfo.cpu,
                    gpu: SystemInfo.gpu,
                    memory: SystemInfo.memory,
                    battery: {
                        hasBattery: BatteryService.hasBattery,
                        percentage: BatteryService.percentage,
                        charging: BatteryService.charging
                    },
                    audio: {
                        volumePercent: Math.round((AudioService.volume ?? 0) * 100),
                        muted: AudioService.muted
                    },
                    brightnessPercent: BrightnessService.focused ? Math.round((BrightnessService.value ?? 1.0) * 100) : null,
                    nightLight: NightLightService.active,
                    caffeine: CaffeineService.active,
                    gameMode: GameModeService.active,
                    powerProfile: PowerProfileService.activeProfile
                };
                if (SystemInfo.ramTotalLabel !== "—") {
                    data.ramUsed = SystemInfo.ramUsedLabel;
                    data.ramTotal = SystemInfo.ramTotalLabel;
                    data.cpuUsagePercent = Math.round(SystemInfo.cpuUsage);
                    data.ramUsagePercent = Math.round(SystemInfo.ramUsage);
                }
                return _ok(data, "read");
            }
        },
        get_media_status: {
            group: "systemInfo", icon: "music-note",
            desc: "Get active media player metadata and playback state (title, artist, album, playing/paused).",
            label: () => "Media status",
            run: () => {
                const p = MediaPlayerState.displayPlayer;
                if (!p)
                    return _ok({ active: false }, "no player");
                const playing = p.playbackState === MprisPlaybackState.Playing;
                return _ok({
                    active: true,
                    identity: p.identity ?? "",
                    trackTitle: p.trackTitle ?? "",
                    trackArtist: p.trackArtist ?? "",
                    trackAlbum: p.trackAlbum ?? "",
                    isPlaying: playing
                }, playing ? "playing" : "paused");
            }
        },
        get_weather: {
            group: "systemInfo", icon: "wb-sunny",
            desc: "Get current weather conditions, temperature, high/low, and location.",
            label: () => "Weather",
            run: () => _ok({
                ready: WeatherReadout.ready,
                location: WeatherReadout.location,
                temp: WeatherReadout.temp,
                high: WeatherReadout.high,
                low: WeatherReadout.low,
                desc: WeatherReadout.desc
            }, WeatherReadout.ready ? (WeatherReadout.temp + " " + WeatherReadout.desc) : "unavailable")
        },
        get_calendar_events: {
            group: "systemInfo", icon: "calendar-month",
            desc: "Get upcoming calendar events within the next N days (default 7, up to 20 events).",
            params: { days: { type: "integer", description: "Days ahead to look (1-90, default 7)." } },
            label: a => a.days ? ("Calendar (" + a.days + "d)") : "Calendar",
            run: args => {
                const days = _clampInt(args.days, 7, 1, 90);
                const now = Date.now();
                const occ = (CalendarService.occurrences(now, now + days * 86400000) ?? [])
                    .slice()
                    .sort((a, b) => (a.start ?? 0) - (b.start ?? 0));
                const events = occ.slice(0, 20).map(e => ({
                    title: e.title ?? "",
                    start: new Date(e.start).toISOString(),
                    end: new Date(e.end).toISOString(),
                    allDay: !!e.allDay,
                    location: e.location ?? "",
                    calendar: e.calendar ?? ""
                }));
                return _ok({ days: days, totalCount: occ.length, events: events }, events.length + (events.length === 1 ? " event" : " events"));
            }
        },
        get_screentime: {
            group: "systemInfo", icon: "analog-clock",
            desc: "Get today's screen time summary, unlocks, notifications, categories, and top apps.",
            label: () => "Screen time",
            run: () => {
                const data = JSON.parse(ScreenTimeService.todayJson());
                return _ok(data, Math.round((data?.seconds ?? 0) / 60) + " min");
            }
        },
        get_notifications: {
            group: "systemInfo", icon: "notifications",
            desc: "Get Do Not Disturb state and up to 10 recent notification history entries.",
            label: () => "Notifications",
            run: () => {
                const recent = [];
                const n = Math.min(10, NotificationService.historyModel.count);
                for (let i = 0; i < n; i++) {
                    const e = NotificationService.historyModel.get(i);
                    recent.push({
                        appName: e.appName ?? "",
                        summary: e.summary ?? "",
                        body: e.body ?? "",
                        time: e.time ?? 0,
                        urgency: e.urgency ?? "normal",
                        count: e.count ?? 1,
                        live: !!e.live
                    });
                }
                return _ok({ dnd: NotificationService.dnd, totalHistory: NotificationService.historyModel.count, recent: recent }, recent.length + " recent");
            }
        },

        set_volume: {
            group: "systemControl", icon: "volume-up",
            desc: "Set system audio output volume percentage (0-100) and/or mute state.",
            params: {
                percent: { type: "number", description: "Target volume percentage (0-100)." },
                mute: { type: "boolean", description: "Set true to mute or false to unmute." }
            },
            label: () => "Volume",
            run: args => {
                const hasPercent = args.percent !== undefined && args.percent !== null;
                const hasMute = typeof args.mute === "boolean";
                if (!hasPercent && !hasMute)
                    return _err("provide percent and/or mute", "missing args");

                let pct = Math.round((AudioService.volume ?? 0) * 100);
                if (hasPercent) {
                    if (!Number.isFinite(Number(args.percent)))
                        return _err("invalid percent value", "invalid percent");
                    pct = _clampInt(args.percent, pct, 0, 100);
                    AudioService.setVolume(pct / 100.0);
                }
                if (hasMute && args.mute !== AudioService.muted)
                    AudioService.toggleMute();
                const muted = hasMute ? args.mute : AudioService.muted;
                return _ok({ volumePercent: pct, muted: muted }, muted ? "muted" : (pct + "%"));
            }
        },
        set_brightness: {
            group: "systemControl", icon: "wb-sunny",
            desc: "Set screen brightness percentage (0-100).",
            params: { percent: { type: "number", description: "Target brightness percentage (0-100)." } },
            required: ["percent"],
            label: () => "Brightness",
            run: args => {
                if (args.percent === undefined || args.percent === null)
                    return _err("percent is required", "missing percent");
                if (!Number.isFinite(Number(args.percent)))
                    return _err("invalid percent value", "invalid percent");
                if (!BrightnessService.focused)
                    return _err("no controllable monitor found", "no monitor");
                const pct = _clampInt(args.percent, 50, 0, 100);
                BrightnessService.setBrightness(pct / 100.0);
                return _ok({ brightnessPercent: pct }, pct + "%");
            }
        },
        toggle_quick_setting: {
            group: "systemControl", icon: "tune",
            desc: "Toggle or set a quick setting: nightlight, caffeine, gamemode, or power_profile.",
            params: {
                target: { type: "string", enum: ["nightlight", "caffeine", "gamemode", "power_profile"], description: "Quick setting to control." },
                enabled: { type: "boolean", description: "Explicit state for nightlight/caffeine/gamemode. Omit to toggle." },
                profile: { type: "string", enum: ["balanced", "power-saver", "performance"], description: "Explicit profile for power_profile. Omit to cycle." }
            },
            required: ["target"],
            label: a => "Quick setting: " + String(a.target ?? "setting").replace(/_/g, " "),
            run: args => {
                const target = String(args.target ?? "");
                const hasEnabled = typeof args.enabled === "boolean";
                if (target === "nightlight" || target === "caffeine") {
                    const svc = target === "nightlight" ? NightLightService : CaffeineService;
                    if (!hasEnabled || svc.active !== args.enabled)
                        svc.toggle();
                    return _ok({ target: target, active: svc.active }, svc.active ? "on" : "off");
                }
                if (target === "gamemode") {
                    const desired = hasEnabled ? args.enabled : !GameModeService.active;
                    const changed = desired !== GameModeService.active;
                    if (changed)
                        GameModeService.toggle();
                    return _ok({ target: target, active: desired, pending: changed }, desired ? "on" : "off");
                }
                if (target === "power_profile") {
                    if (args.profile !== undefined && args.profile !== null && String(args.profile) !== "") {
                        const profile = String(args.profile);
                        const idx = PowerProfileService.profiles.indexOf(profile);
                        if (idx < 0)
                            return _err("invalid power profile: " + profile, "invalid profile");
                        PowerProfileService.setProfile(idx);
                    } else {
                        PowerProfileService.cycle(1);
                    }
                    return _ok({ target: target, profile: PowerProfileService.activeProfile }, PowerProfileService.activeProfile);
                }
                return _err("invalid target: " + target, "invalid target");
            }
        },
        media_control: {
            group: "systemControl", icon: "play-pause",
            desc: "Control playback on the active MPRIS media player.",
            params: { action: { type: "string", enum: ["play", "pause", "toggle", "next", "previous"], description: "Playback action." } },
            required: ["action"],
            label: a => "Media: " + (a.action ?? ""),
            run: args => {
                const p = MediaPlayerState.displayPlayer;
                if (!p)
                    return _err("no active media player", "no player");
                const action = String(args.action ?? "");
                const ops = { play: () => p.play(), pause: () => p.pause(), toggle: () => p.togglePlaying(), next: () => p.next(), previous: () => p.previous() };
                if (!ops[action])
                    return _err("invalid media action: " + action, "invalid action");
                ops[action]();
                return _ok({ action: action, identity: p.identity ?? "", trackTitle: p.trackTitle ?? "" }, action);
            }
        },
        pomodoro_control: {
            group: "systemControl", icon: "vertical-clock",
            desc: "Control the Pomodoro timer.",
            params: { action: { type: "string", enum: ["resume", "pause", "toggle", "skip", "restart"], description: "Timer action." } },
            required: ["action"],
            label: a => "Pomodoro: " + (a.action ?? ""),
            run: args => {
                const action = String(args.action ?? "");
                const ops = { resume: () => PomodoroService.resume(), pause: () => PomodoroService.pause(), toggle: () => PomodoroService.toggle(), skip: () => PomodoroService.skip(), restart: () => PomodoroService.restart() };
                if (!ops[action])
                    return _err("invalid pomodoro action: " + action, "invalid action");
                ops[action]();
                return _ok({ action: action, running: PomodoroService.running, phase: PomodoroService.stepType, remainingMs: PomodoroService.remainingMs }, action);
            }
        },

        search_settings: {
            group: "shellSettings", icon: "search",
            desc: "Search desktop shell settings by keyword; returns matching paths, labels, types, metadata and current values.",
            params: { query: { type: "string", description: "Search query string." } },
            required: ["query"],
            label: a => 'Settings "' + (a.query ?? "") + '"',
            run: args => {
                const q = String(args.query ?? "").trim();
                if (!q)
                    return _err("query is required", "missing query");
                const all = JSON.parse(SettingsRegistry.searchJson(q)).filter(e => root._settingAllowed(e));
                const list = all.slice(0, 15).map(e => Object.assign(e, { value: JSON.parse(SettingsRegistry.getJson(e.path)).value }));
                return _ok({ totalMatches: all.length, results: list }, list.length + (list.length === 1 ? " match" : " matches"));
            }
        },
        get_setting: {
            group: "shellSettings", icon: "settings",
            desc: "Get the current value and metadata of a shell setting by dot-separated path.",
            params: { path: { type: "string", description: "Setting path (from search_settings)." } },
            required: ["path"],
            label: a => "Read " + (a.path ?? "setting"),
            run: args => root._withSettingPath(args, path => {
                const parsed = JSON.parse(SettingsRegistry.getJson(path));
                return parsed?.error ? _err(String(parsed.error), "not found") : _ok(parsed, String(parsed?.value ?? ""));
            })
        },
        set_setting: {
            group: "shellSettings", icon: "settings",
            desc: "Set a shell setting to a new value by dot-separated path.",
            params: {
                path: { type: "string", description: "Setting path (from search_settings)." },
                value: { type: "string", description: "New value as a string (e.g. 'true', '50', 'dark')." }
            },
            required: ["path", "value"],
            label: a => "Set " + (a.path ?? "setting"),
            run: args => root._withSettingPath(args, path => {
                if (args.value === undefined || args.value === null)
                    return _err("value is required", "missing value");
                const res = String(SettingsRegistry.apply(path, String(args.value)));
                return res.startsWith("error:") ? _err(res, "failed") : _ok({ path: path, result: res }, "updated");
            })
        },
        toggle_setting: {
            group: "shellSettings", icon: "settings",
            desc: "Toggle a boolean switch shell setting by dot-separated path.",
            params: { path: { type: "string", description: "Setting path of a switch setting." } },
            required: ["path"],
            label: a => "Toggle " + (a.path ?? "setting"),
            run: args => root._withSettingPath(args, path => {
                const res = String(SettingsRegistry.toggle(path));
                return res.startsWith("error:") ? _err(res, "failed") : _ok({ path: path, result: res }, "toggled");
            })
        }
    })

    readonly property var _blockedSettingPages: ["aiassistant", "powermenu", "network", "system"]

    function _settingAllowed(entry): bool {
        return !root._blockedSettingPages.includes(entry.pageId) && !entry.meta?.password;
    }

    function _settingBlocked(path): bool {
        const entry = SettingsRegistry._ensureEntrySource(path);
        return !!entry && !root._settingAllowed(entry);
    }

    function _withSettingPath(args, fn): var {
        const path = String(args.path ?? "").trim();
        if (!path)
            return _err("path is required", "missing path");
        if (root._settingBlocked(path))
            return _err("this setting is not available to the assistant", "blocked");
        return fn(path);
    }

    function _declaration(tool): var {
        const entry = tool.entry;
        return {
            name: tool.name,
            description: entry.desc,
            parameters: {
                type: "object",
                properties: entry.params ?? {},
                required: entry.required ?? []
            }
        };
    }

    function detectNativeSearch(cfg): string {
        const apiType = cfg?.apiType ?? "";
        const endpoint = (cfg?.endpoint ?? "").toLowerCase();
        const model = (cfg?.model ?? "").toLowerCase();
        if (apiType === "gemini")
            return "gemini_google_search";
        if (apiType === "openai") {
            if (endpoint.includes("openrouter.ai"))
                return "openrouter_web";
            if (endpoint.includes("api.perplexity.ai"))
                return "perplexity_builtin";
            if (endpoint.includes("api.openai.com") && model.includes("search-preview"))
                return "openai_search_preview";
        }
        return "";
    }

    function resolveWebSearch(cfg, forceFallback): var {
        const toolsCfg = cfg?.tools ?? {};
        if (toolsCfg.webSearch !== true)
            return { mode: "none", kind: "" };
        const mode = cfg?.webSearchMode ?? "auto";
        const nativeKind = detectNativeSearch(cfg);
        const supportsTools = cfg?.supportsTools === true;
        const hasOtherTools = supportsTools && (toolsCfg.systemInfo === true || toolsCfg.systemControl === true || toolsCfg.shellSettings === true);

        if (forceFallback || mode === "fallback")
            return supportsTools ? { mode: "fallback", kind: "" } : { mode: "none", kind: "" };
        if (mode === "native")
            return nativeKind ? { mode: "native", kind: nativeKind } : { mode: "none", kind: "" };
        if (nativeKind === "openai_search_preview" && hasOtherTools)
            return { mode: "fallback", kind: "" };
        if (nativeKind)
            return { mode: "native", kind: nativeKind };
        return supportsTools ? { mode: "fallback", kind: "" } : { mode: "none", kind: "" };
    }

    function activeToolsFor(cfg, forceFallback): var {
        if (cfg?.supportsTools !== true)
            return [];
        const toolsCfg = cfg?.tools ?? {};
        const enabledGroups = {
            webSearch: resolveWebSearch(cfg, forceFallback).mode === "fallback",
            systemInfo: toolsCfg.systemInfo === true,
            systemControl: toolsCfg.systemControl === true,
            shellSettings: toolsCfg.shellSettings === true
        };
        const out = [];
        for (const name of Object.keys(root._registry)) {
            const entry = root._registry[name];
            if (enabledGroups[entry.group] === true)
                out.push({ name: name, description: entry.desc, entry: entry });
        }
        return out;
    }

    function toOpenAiTools(toolList): var {
        return (toolList || []).map(t => ({
            type: "function",
            function: root._declaration(t)
        }));
    }

    function toGeminiTools(toolList, nativeSearchKind): var {
        const out = [];
        const list = toolList || [];
        if (list.length > 0) {
            out.push({
                functionDeclarations: list.map(t => {
                    const decl = root._declaration(t);
                    if (Object.keys(decl.parameters.properties).length === 0)
                        delete decl.parameters;
                    return decl;
                })
            });
        }
        if (nativeSearchKind === "gemini_google_search")
            out.push({ google_search: {} });
        return out;
    }

    function toolLabel(name, args): string {
        const entry = root._registry[name];
        if (entry?.label)
            return entry.label(root._parseArgs(args));
        return String(name || "").replace(/_/g, " ");
    }

    function toolIcon(name): string {
        return root._registry[name]?.icon ?? "function";
    }

    function executeBatch(calls, allowedToolNames, callbacks, onDone): var {
        if (!Array.isArray(calls) || calls.length === 0) {
            Qt.callLater(() => { if (onDone) onDone([]); });
            return () => {};
        }

        const cb = callbacks ?? {};
        const allowedSet = {};
        for (const n of allowedToolNames ?? [])
            allowedSet[n] = true;

        let cancelled = false;
        let remaining = calls.length;
        const results = new Array(calls.length);
        const cleanups = [];

        const finishOne = (index, call, outcome) => {
            if (cancelled)
                return;
            const res = {
                id: call.id ?? "",
                name: call.name ?? "",
                ok: !!outcome.ok,
                content: root._encodeContent(outcome.ok ? outcome.data : { error: outcome.error })
            };
            if (Array.isArray(outcome.citations) && outcome.citations.length > 0) {
                res.citations = outcome.citations;
                if (cb.onCitations)
                    cb.onCitations(outcome.citations);
            }
            results[index] = res;
            if (--remaining === 0 && onDone)
                Qt.callLater(() => { if (!cancelled) onDone(results); });
        };

        for (let i = 0; i < calls.length; i++) {
            const call = calls[i];
            const args = root._parseArgs(call.args);
            const name = call.name ?? "";

            const stepId = cb.onStepAdd ? cb.onStepAdd({
                name: name,
                icon: root.toolIcon(name),
                label: root.toolLabel(name, args),
                status: "running",
                summary: ""
            }) : -1;

            const completeDirect = outcome => {
                if (cancelled)
                    return;
                if (cb.onStepUpdate && stepId >= 0) {
                    cb.onStepUpdate(stepId, {
                        status: outcome.ok ? "done" : "error",
                        summary: outcome.summary || (outcome.ok ? "done" : (outcome.error || "error"))
                    });
                }
                finishOne(i, call, outcome);
            };

            if (!allowedSet[name]) {
                completeDirect(_err("tool not enabled: " + name, "disabled"));
            } else {
                const cancelTool = root._runSingleTool(name, args, completeDirect, () => cancelled);
                if (cancelTool)
                    cleanups.push(cancelTool);
            }
        }

        return () => {
            if (cancelled)
                return;
            cancelled = true;
            for (const fn of cleanups) {
                try { fn(); } catch (e) {}
            }
        };
    }

    function _runSingleTool(name, args, cb, isCancelled): var {
        const entry = root._registry[name];
        if (!entry) {
            cb(_err("unknown tool: " + name, "unknown tool"));
            return null;
        }
        if (entry.async) {
            const p = root._runWebTool(name, args, cb, isCancelled);
            return () => {
                if (!p)
                    return;
                try {
                    p.signal(15);
                    p.running = false;
                } catch (e) {}
            };
        }
        let outcome;
        try {
            outcome = entry.run(args);
        } catch (e) {
            outcome = _err(String(e), "error");
        }
        cb(outcome);
        return null;
    }

    function _parseArgs(args): var {
        if (typeof args === "string") {
            try {
                const parsed = JSON.parse(args);
                return (parsed && typeof parsed === "object") ? parsed : {};
            } catch (e) {
                return {};
            }
        }
        return (args && typeof args === "object") ? args : {};
    }

    function _encodeContent(payload): string {
        const str = JSON.stringify(payload);
        return str.length > root._maxContentChars
            ? str.slice(0, root._maxContentChars - 15) + "... [truncated]"
            : str;
    }

    function _runWebTool(name, args, cb, isCancelled): var {
        const cmd = name === "web_search"
            ? ["python3", root._scriptPath, "search", String(args.query ?? "").trim(), "--limit", String(_clampInt(args.limit, 5, 1, 10)), "--read", String(_clampInt(args.read, 0, 0, 3))]
            : ["python3", root._scriptPath, "fetch", String(args.url ?? "").trim(), "--max-chars", "12000"];

        const proc = procComponent.createObject(root);
        proc.command = cmd;
        let pending = 3;
        let exitCode = -1;

        const onPartDone = () => {
            if (--pending > 0)
                return;
            const outText = (proc.stdout?.text ?? "").trim();
            const errText = (proc.stderr?.text ?? "").trim();
            proc.destroy();
            if (isCancelled())
                return;

            let parsed = null;
            try {
                if (outText)
                    parsed = JSON.parse(outText);
            } catch (e) {}

            if (exitCode !== 0 || !parsed?.ok) {
                const msg = parsed?.error || errText || outText || ("exit code " + exitCode);
                cb(_err(String(msg), "failed"));
                return;
            }

            if (name === "web_search") {
                const citations = (parsed.results ?? [])
                    .filter(item => item?.url)
                    .map(item => ({ title: String(item.title || item.url).trim(), url: String(item.url).trim() }));
                cb({
                    ok: true,
                    data: parsed,
                    citations: citations,
                    summary: citations.length + (citations.length === 1 ? " result" : " results")
                });
            } else {
                const len = String(parsed.content ?? "").length;
                cb(_ok(parsed, len > 0 ? (len + " chars") : "fetched"));
            }
        };

        proc.stdout.streamFinished.connect(onPartDone);
        proc.stderr.streamFinished.connect(onPartDone);
        proc.onExited.connect(code => {
            exitCode = code;
            onPartDone();
        });
        proc.running = true;
        return proc;
    }
}
