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

    readonly property var _toolDefs: [
        // webSearch
        {
            name: "web_search",
            group: "webSearch",
            description: "Search the web for current information and return matching titles, URLs, and snippets.",
            parameters: {
                type: "object",
                properties: {
                    query: { type: "string", description: "Search query string." },
                    limit: { type: "integer", description: "Maximum number of results to return (1 to 10, default 5)." }
                },
                required: ["query"]
            }
        },
        {
            name: "fetch_url",
            group: "webSearch",
            description: "Fetch a web page by HTTP/HTTPS URL and extract its readable text content.",
            parameters: {
                type: "object",
                properties: {
                    url: { type: "string", description: "The http:// or https:// URL to fetch." }
                },
                required: ["url"]
            }
        },

        // systemInfo
        {
            name: "get_system_status",
            group: "systemInfo",
            description: "Get current system status including distro, compositor, kernel, uptime, CPU/GPU/memory info, battery, audio volume/mute, screen brightness, night light, caffeine, game mode, and power profile.",
            parameters: {
                type: "object",
                properties: {}
            }
        },
        {
            name: "get_media_status",
            group: "systemInfo",
            description: "Get currently active media player metadata and playback state (title, artist, album, playing/paused).",
            parameters: {
                type: "object",
                properties: {}
            }
        },
        {
            name: "get_weather",
            group: "systemInfo",
            description: "Get current weather conditions, temperature, high/low, and location.",
            parameters: {
                type: "object",
                properties: {}
            }
        },
        {
            name: "get_calendar_events",
            group: "systemInfo",
            description: "Get upcoming calendar events within the next N days (default 7, up to 20 events).",
            parameters: {
                type: "object",
                properties: {
                    days: { type: "integer", description: "Number of days ahead to look (1 to 90, default 7)." }
                }
            }
        },
        {
            name: "get_screentime",
            group: "systemInfo",
            description: "Get today's screen time summary, unlocks, notifications, categories, and top apps.",
            parameters: {
                type: "object",
                properties: {}
            }
        },
        {
            name: "get_notifications",
            group: "systemInfo",
            description: "Get Do Not Disturb state and up to 10 recent notification history entries.",
            parameters: {
                type: "object",
                properties: {}
            }
        },

        // systemControl
        {
            name: "set_volume",
            group: "systemControl",
            description: "Set the system audio output volume percentage (0-100) and/or mute state.",
            parameters: {
                type: "object",
                properties: {
                    percent: { type: "number", description: "Target volume percentage from 0 to 100." },
                    mute: { type: "boolean", description: "Set true to mute or false to unmute." }
                }
            }
        },
        {
            name: "set_brightness",
            group: "systemControl",
            description: "Set the screen brightness percentage (0-100).",
            parameters: {
                type: "object",
                properties: {
                    percent: { type: "number", description: "Target brightness percentage from 0 to 100." }
                },
                required: ["percent"]
            }
        },
        {
            name: "toggle_quick_setting",
            group: "systemControl",
            description: "Toggle or set a quick setting: nightlight, caffeine, gamemode, or power_profile.",
            parameters: {
                type: "object",
                properties: {
                    target: {
                        type: "string",
                        enum: ["nightlight", "caffeine", "gamemode", "power_profile"],
                        description: "Quick setting to control."
                    },
                    enabled: {
                        type: "boolean",
                        description: "Explicit target state for nightlight, caffeine, or gamemode. Omit to toggle."
                    },
                    profile: {
                        type: "string",
                        enum: ["balanced", "power-saver", "performance"],
                        description: "Explicit profile when target is power_profile. Omit to cycle."
                    }
                },
                required: ["target"]
            }
        },
        {
            name: "media_control",
            group: "systemControl",
            description: "Control playback on the active MPRIS media player.",
            parameters: {
                type: "object",
                properties: {
                    action: {
                        type: "string",
                        enum: ["play", "pause", "toggle", "next", "previous"],
                        description: "Playback action to perform."
                    }
                },
                required: ["action"]
            }
        },
        {
            name: "pomodoro_control",
            group: "systemControl",
            description: "Control the Pomodoro timer.",
            parameters: {
                type: "object",
                properties: {
                    action: {
                        type: "string",
                        enum: ["resume", "pause", "toggle", "skip", "restart"],
                        description: "Timer action to perform."
                    }
                },
                required: ["action"]
            }
        },

        // shellSettings
        {
            name: "search_settings",
            group: "shellSettings",
            description: "Search desktop shell settings by keyword and return matching setting paths, labels, types, and metadata.",
            parameters: {
                type: "object",
                properties: {
                    query: { type: "string", description: "Search query string." }
                },
                required: ["query"]
            }
        },
        {
            name: "get_setting",
            group: "shellSettings",
            description: "Get the current value and metadata of a shell setting by its dot-separated path.",
            parameters: {
                type: "object",
                properties: {
                    path: { type: "string", description: "Setting path (from search_settings)." }
                },
                required: ["path"]
            }
        },
        {
            name: "set_setting",
            group: "shellSettings",
            description: "Set a shell setting to a new value by its dot-separated path.",
            parameters: {
                type: "object",
                properties: {
                    path: { type: "string", description: "Setting path (from search_settings)." },
                    value: { type: "string", description: "New value as a string (e.g. 'true', '50', 'dark')." }
                },
                required: ["path", "value"]
            }
        },
        {
            name: "toggle_setting",
            group: "shellSettings",
            description: "Toggle a boolean switch shell setting by its dot-separated path.",
            parameters: {
                type: "object",
                properties: {
                    path: { type: "string", description: "Setting path of a switch setting." }
                },
                required: ["path"]
            }
        }
    ]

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

    function resolveWebSearchStrategy(cfg, forceFallback): string {
        const toolsCfg = cfg?.tools ?? {};
        if (toolsCfg.webSearch !== true)
            return "none";
        const mode = cfg?.webSearchMode ?? "auto";
        const nativeKind = detectNativeSearch(cfg);
        const supportsTools = cfg?.supportsTools === true;
        const hasOtherTools = supportsTools && (toolsCfg.systemInfo === true || toolsCfg.systemControl === true || toolsCfg.shellSettings === true);
        if (forceFallback)
            return supportsTools ? "fallback" : "none";
        if (mode === "fallback")
            return supportsTools ? "fallback" : "none";
        if (mode === "native")
            return nativeKind !== "" ? ("native:" + nativeKind) : "none";
        if (nativeKind === "openai_search_preview" && hasOtherTools)
            return supportsTools ? "fallback" : ("native:" + nativeKind);
        if (nativeKind !== "")
            return "native:" + nativeKind;
        if (supportsTools)
            return "fallback";
        return "none";
    }

    function activeToolsFor(cfg, forceFallback): var {
        if (cfg?.supportsTools !== true)
            return [];
        const toolsCfg = cfg?.tools ?? {};
        const enabledGroups = {
            webSearch: resolveWebSearchStrategy(cfg, forceFallback) === "fallback",
            systemInfo: toolsCfg.systemInfo === true,
            systemControl: toolsCfg.systemControl === true,
            shellSettings: toolsCfg.shellSettings === true
        };
        return root._toolDefs.filter(t => enabledGroups[t.group] === true);
    }

    function toOpenAiTools(toolList): var {
        return (toolList || []).map(t => ({
            type: "function",
            function: {
                name: t.name,
                description: t.description,
                parameters: t.parameters
            }
        }));
    }

    function toGeminiTools(toolList, nativeSearchKind): var {
        const out = [];
        const list = toolList || [];
        if (list.length > 0) {
            out.push({
                functionDeclarations: list.map(t => {
                    const decl = {
                        name: t.name,
                        description: t.description
                    };
                    // Gemini rejects OBJECT schemas with an empty properties map, so
                    // zero-argument tools must omit `parameters` entirely.
                    const props = t.parameters?.properties;
                    if (props && Object.keys(props).length > 0)
                        decl.parameters = t.parameters;
                    return decl;
                })
            });
        }
        if (nativeSearchKind === "gemini_google_search")
            out.push({ google_search: {} });
        return out;
    }

    function toolLabel(name, args): string {
        const a = root._parseArgs(args);
        switch (name) {
        case "web_search":
            return 'Search: "' + (a?.query ?? "") + '"';
        case "fetch_url":
            return "Read: " + (a?.url ?? "");
        case "set_volume":
            return "Set volume";
        case "set_brightness":
            return "Set brightness";
        case "toggle_quick_setting":
            return "Toggle " + (a?.target ?? "setting");
        case "media_control":
            return "Media: " + (a?.action ?? "");
        case "pomodoro_control":
            return "Pomodoro: " + (a?.action ?? "");
        case "search_settings":
            return "Search settings: " + (a?.query ?? "");
        case "get_setting":
        case "set_setting":
        case "toggle_setting":
            return "Setting: " + (a?.path ?? "");
        default:
            return String(name || "").replace(/_/g, " ");
        }
    }

    function executeBatch(calls, onProgress, onDone): var {
        if (!Array.isArray(calls) || calls.length === 0) {
            Qt.callLater(() => {
                if (onDone)
                    onDone([]);
            });
            return () => {};
        }

        let cancelled = false;
        let remaining = calls.length;
        const results = new Array(calls.length);
        const procs = [];

        const finishOne = (index, call, outcome) => {
            if (cancelled)
                return;
            const content = root._encodeContent(outcome.ok ? outcome.data : { error: outcome.error });
            const res = {
                id: call.id ?? "",
                name: call.name ?? "",
                ok: !!outcome.ok,
                content: content
            };
            const step = {
                status: outcome.ok ? "done" : "error",
                summary: outcome.summary || (outcome.ok ? "done" : (outcome.error || "error"))
            };
            if (Array.isArray(outcome.citations) && outcome.citations.length > 0) {
                res.citations = outcome.citations;
                step.citations = outcome.citations;
            }
            results[index] = res;
            if (onProgress)
                onProgress(index, step);
            remaining--;
            if (remaining === 0 && onDone)
                Qt.callLater(() => {
                    if (!cancelled)
                        onDone(results);
                });
        };

        for (let i = 0; i < calls.length; i++) {
            const call = calls[i];
            const args = root._parseArgs(call.args);
            const name = call.name ?? "";
            if (name === "web_search" || name === "fetch_url") {
                const p = root._runWebTool(name, args, outcome => finishOne(i, call, outcome), () => cancelled);
                if (p)
                    procs.push(p);
            } else {
                finishOne(i, call, root._runSyncTool(name, args));
            }
        }

        return () => {
            if (cancelled)
                return;
            cancelled = true;
            for (const p of procs) {
                try {
                    p.signal(15);
                    p.running = false;
                } catch (e) {
                }
            }
        };
    }

    function _scriptPath(): string {
        return decodeURIComponent(Qt.resolvedUrl("../scripts/web-search.py").toString().replace(/^file:\/\//, ""));
    }

    function _parseArgs(args): var {
        if (args === null || args === undefined)
            return {};
        if (typeof args === "string") {
            try {
                const parsed = JSON.parse(args);
                return (parsed && typeof parsed === "object") ? parsed : {};
            } catch (e) {
                return {};
            }
        }
        return typeof args === "object" ? args : {};
    }

    function _encodeContent(payload): string {
        let str = JSON.stringify(payload);
        if (str.length > root._maxContentChars)
            str = str.slice(0, root._maxContentChars - 15) + "... [truncated]";
        return str;
    }

    function _extractCitations(parsed): var {
        const list = Array.isArray(parsed) ? parsed : (Array.isArray(parsed?.results) ? parsed.results : []);
        const out = [];
        for (const item of list) {
            const url = String(item?.url ?? "").trim();
            if (!url)
                continue;
            out.push({
                title: String(item?.title ?? url).trim() || url,
                url: url
            });
        }
        return out;
    }

    function _runWebTool(name, args, cb, isCancelled): var {
        let cmd = null;
        if (name === "web_search") {
            const query = String(args?.query ?? "").trim();
            if (!query) {
                Qt.callLater(() => cb({ ok: false, error: "query is required", summary: "missing query" }));
                return null;
            }
            const rawLimit = args?.limit !== undefined ? Number(args.limit) : 5;
            const limit = Number.isFinite(rawLimit) ? Math.max(1, Math.min(10, Math.round(rawLimit))) : 5;
            cmd = ["python3", root._scriptPath(), "search", query, "--limit", String(limit)];
        } else {
            const url = String(args?.url ?? "").trim();
            if (!/^https?:\/\//i.test(url)) {
                Qt.callLater(() => cb({ ok: false, error: "url must start with http:// or https://", summary: "invalid url" }));
                return null;
            }
            cmd = ["python3", root._scriptPath(), "fetch", url, "--max-chars", "12000"];
        }

        const proc = procComponent.createObject(root);
        proc.command = cmd;
        let outDone = false;
        let errDone = false;
        let exited = false;
        let exitCode = -1;

        const maybeFinish = () => {
            if (!outDone || !errDone || !exited)
                return;
            const outText = (proc.stdout?.text ?? "").trim();
            const errText = (proc.stderr?.text ?? "").trim();
            proc.destroy();
            if (isCancelled())
                return;

            let parsed = null;
            if (outText) {
                try {
                    parsed = JSON.parse(outText);
                } catch (e) {
                    parsed = null;
                }
            }

            if (exitCode !== 0 || (parsed && parsed.error && !parsed.results)) {
                const msg = parsed?.error || errText || outText || ("exit code " + exitCode);
                cb({ ok: false, error: String(msg), summary: "failed" });
                return;
            }

            if (!parsed) {
                cb({ ok: false, error: "invalid output from web search script", summary: "invalid output" });
                return;
            }

            if (name === "web_search") {
                const citations = root._extractCitations(parsed);
                cb({
                    ok: true,
                    data: parsed,
                    citations: citations,
                    summary: citations.length + (citations.length === 1 ? " result" : " results")
                });
            } else {
                const len = String(parsed?.content ?? parsed?.text ?? "").length;
                cb({
                    ok: true,
                    data: parsed,
                    summary: len > 0 ? (len + " chars") : "fetched"
                });
            }
        };

        proc.stdout.streamFinished.connect(() => {
            outDone = true;
            maybeFinish();
        });
        proc.stderr.streamFinished.connect(() => {
            errDone = true;
            maybeFinish();
        });
        proc.onExited.connect(code => {
            exitCode = code;
            exited = true;
            maybeFinish();
        });

        proc.running = true;
        return proc;
    }

    function _runSyncTool(name, args): var {
        try {
            switch (name) {
            case "get_system_status":
                return root._toolSystemStatus();
            case "get_media_status":
                return root._toolMediaStatus();
            case "get_weather":
                return root._toolWeather();
            case "get_calendar_events":
                return root._toolCalendarEvents(args);
            case "get_screentime":
                return root._toolScreentime();
            case "get_notifications":
                return root._toolNotifications();
            case "set_volume":
                return root._toolSetVolume(args);
            case "set_brightness":
                return root._toolSetBrightness(args);
            case "toggle_quick_setting":
                return root._toolToggleQuickSetting(args);
            case "media_control":
                return root._toolMediaControl(args);
            case "pomodoro_control":
                return root._toolPomodoroControl(args);
            case "search_settings":
                return root._toolSearchSettings(args);
            case "get_setting":
                return root._toolGetSetting(args);
            case "set_setting":
                return root._toolSetSetting(args);
            case "toggle_setting":
                return root._toolToggleSetting(args);
            default:
                return { ok: false, error: "unknown tool: " + name, summary: "unknown tool" };
            }
        } catch (e) {
            return { ok: false, error: String(e), summary: "error" };
        }
    }

    function _toolSystemStatus(): var {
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
        return { ok: true, data: data, summary: "read status" };
    }

    function _toolMediaStatus(): var {
        const p = MediaPlayerState.displayPlayer;
        if (!p)
            return { ok: true, data: { active: false }, summary: "no player" };
        const playing = p.playbackState === MprisPlaybackState.Playing;
        return {
            ok: true,
            data: {
                active: true,
                identity: p.identity ?? "",
                trackTitle: p.trackTitle ?? "",
                trackArtist: p.trackArtist ?? "",
                trackAlbum: p.trackAlbum ?? "",
                isPlaying: playing
            },
            summary: playing ? "playing" : "paused"
        };
    }

    function _toolWeather(): var {
        return {
            ok: true,
            data: {
                ready: WeatherReadout.ready,
                location: WeatherReadout.location,
                temp: WeatherReadout.temp,
                high: WeatherReadout.high,
                low: WeatherReadout.low,
                desc: WeatherReadout.desc
            },
            summary: WeatherReadout.ready ? (WeatherReadout.temp + " " + WeatherReadout.desc) : "unavailable"
        };
    }

    function _toolCalendarEvents(args): var {
        const rawDays = args?.days !== undefined ? Number(args.days) : 7;
        const days = Number.isFinite(rawDays) ? Math.max(1, Math.min(90, Math.round(rawDays))) : 7;
        const now = Date.now();
        const occ = (CalendarService.occurrences(now, now + days * 86400000) ?? [])
            .slice()
            .sort((a, b) => (a.start ?? 0) - (b.start ?? 0));
        const capped = occ.slice(0, 20).map(e => ({
            title: e.title ?? "",
            start: new Date(e.start).toISOString(),
            end: new Date(e.end).toISOString(),
            allDay: !!e.allDay,
            location: e.location ?? "",
            calendar: e.calendar ?? ""
        }));
        return {
            ok: true,
            data: {
                days: days,
                totalCount: occ.length,
                events: capped
            },
            summary: capped.length + (capped.length === 1 ? " event" : " events")
        };
    }

    function _toolScreentime(): var {
        const data = JSON.parse(ScreenTimeService.todayJson());
        return {
            ok: true,
            data: data,
            summary: Math.round((data?.seconds ?? 0) / 60) + " min today"
        };
    }

    function _toolNotifications(): var {
        const items = [];
        const n = Math.min(10, NotificationService.historyModel.count);
        for (let i = 0; i < n; i++) {
            const e = NotificationService.historyModel.get(i);
            items.push({
                appName: e.appName ?? "",
                summary: e.summary ?? "",
                body: e.body ?? "",
                time: e.time ?? 0,
                urgency: e.urgency ?? "normal",
                count: e.count ?? 1,
                live: !!e.live
            });
        }
        return {
            ok: true,
            data: {
                dnd: NotificationService.dnd,
                totalHistory: NotificationService.historyModel.count,
                recent: items
            },
            summary: items.length + " recent"
        };
    }

    function _toolSetVolume(args): var {
        const hasPercent = args?.percent !== undefined && args?.percent !== null;
        const hasMute = typeof args?.mute === "boolean";
        if (!hasPercent && !hasMute)
            return { ok: false, error: "provide percent and/or mute", summary: "missing args" };

        let targetPercent = Math.round((AudioService.volume ?? 0) * 100);
        if (hasPercent) {
            const raw = Number(args.percent);
            if (!Number.isFinite(raw))
                return { ok: false, error: "invalid percent value", summary: "invalid percent" };
            targetPercent = Math.max(0, Math.min(100, Math.round(raw)));
            AudioService.setVolume(targetPercent / 100.0);
        }
        if (hasMute && args.mute !== AudioService.muted)
            AudioService.toggleMute();

        const finalMuted = hasMute ? args.mute : AudioService.muted;
        return {
            ok: true,
            data: {
                volumePercent: targetPercent,
                muted: finalMuted
            },
            summary: finalMuted ? "muted" : (targetPercent + "%")
        };
    }

    function _toolSetBrightness(args): var {
        if (args?.percent === undefined || args?.percent === null)
            return { ok: false, error: "percent is required", summary: "missing percent" };
        const raw = Number(args.percent);
        if (!Number.isFinite(raw))
            return { ok: false, error: "invalid percent value", summary: "invalid percent" };
        if (!BrightnessService.focused)
            return { ok: false, error: "no controllable monitor found", summary: "no monitor" };
        const clamped = Math.max(0, Math.min(100, Math.round(raw)));
        BrightnessService.setBrightness(clamped / 100.0);
        return {
            ok: true,
            data: { brightnessPercent: clamped },
            summary: clamped + "%"
        };
    }

    function _toolToggleQuickSetting(args): var {
        const target = String(args?.target ?? "");
        const hasEnabled = typeof args?.enabled === "boolean";
        switch (target) {
        case "nightlight":
            if (!hasEnabled || NightLightService.active !== args.enabled)
                NightLightService.toggle();
            return {
                ok: true,
                data: { target: "nightlight", active: NightLightService.active },
                summary: NightLightService.active ? "on" : "off"
            };
        case "caffeine":
            if (!hasEnabled || CaffeineService.active !== args.enabled)
                CaffeineService.toggle();
            return {
                ok: true,
                data: { target: "caffeine", active: CaffeineService.active },
                summary: CaffeineService.active ? "on" : "off"
            };
        case "gamemode": {
            const desired = hasEnabled ? args.enabled : !GameModeService.active;
            const changed = desired !== GameModeService.active;
            if (changed)
                GameModeService.toggle();
            return {
                ok: true,
                data: { target: "gamemode", active: desired, pending: changed },
                summary: desired ? "on" : "off"
            };
        }
        case "power_profile": {
            if (args?.profile !== undefined && args?.profile !== null && String(args.profile) !== "") {
                const profile = String(args.profile);
                const idx = PowerProfileService.profiles.indexOf(profile);
                if (idx < 0)
                    return { ok: false, error: "invalid power profile: " + profile, summary: "invalid profile" };
                PowerProfileService.setProfile(idx);
            } else {
                PowerProfileService.cycle(1);
            }
            return {
                ok: true,
                data: { target: "power_profile", profile: PowerProfileService.activeProfile },
                summary: PowerProfileService.activeProfile
            };
        }
        default:
            return { ok: false, error: "invalid target: " + target, summary: "invalid target" };
        }
    }

    function _toolMediaControl(args): var {
        const action = String(args?.action ?? "");
        const p = MediaPlayerState.displayPlayer;
        if (!p)
            return { ok: false, error: "no active media player", summary: "no player" };
        switch (action) {
        case "play":
            p.play();
            break;
        case "pause":
            p.pause();
            break;
        case "toggle":
            p.togglePlaying();
            break;
        case "next":
            p.next();
            break;
        case "previous":
            p.previous();
            break;
        default:
            return { ok: false, error: "invalid media action: " + action, summary: "invalid action" };
        }
        return {
            ok: true,
            data: { action: action, identity: p.identity ?? "", trackTitle: p.trackTitle ?? "" },
            summary: action
        };
    }

    function _toolPomodoroControl(args): var {
        const action = String(args?.action ?? "");
        switch (action) {
        case "resume":
            PomodoroService.resume();
            break;
        case "pause":
            PomodoroService.pause();
            break;
        case "toggle":
            PomodoroService.toggle();
            break;
        case "skip":
            PomodoroService.skip();
            break;
        case "restart":
            PomodoroService.restart();
            break;
        default:
            return { ok: false, error: "invalid pomodoro action: " + action, summary: "invalid action" };
        }
        return {
            ok: true,
            data: {
                action: action,
                running: PomodoroService.running,
                phase: PomodoroService.stepType,
                remainingMs: PomodoroService.remainingMs
            },
            summary: action
        };
    }

    function _toolSearchSettings(args): var {
        const query = String(args?.query ?? "").trim();
        if (!query)
            return { ok: false, error: "query is required", summary: "missing query" };
        const all = JSON.parse(SettingsRegistry.searchJson(query));
        const list = Array.isArray(all) ? all.slice(0, 15) : [];
        return {
            ok: true,
            data: {
                totalMatches: Array.isArray(all) ? all.length : 0,
                results: list
            },
            summary: list.length + (list.length === 1 ? " match" : " matches")
        };
    }

    function _toolGetSetting(args): var {
        const path = String(args?.path ?? "").trim();
        if (!path)
            return { ok: false, error: "path is required", summary: "missing path" };
        const parsed = JSON.parse(SettingsRegistry.getJson(path));
        if (parsed?.error)
            return { ok: false, error: String(parsed.error), summary: "not found" };
        return {
            ok: true,
            data: parsed,
            summary: String(parsed?.value ?? "")
        };
    }

    function _toolSetSetting(args): var {
        const path = String(args?.path ?? "").trim();
        if (!path)
            return { ok: false, error: "path is required", summary: "missing path" };
        if (args?.value === undefined || args?.value === null)
            return { ok: false, error: "value is required", summary: "missing value" };
        const res = String(SettingsRegistry.apply(path, String(args.value)));
        if (res.startsWith("error:"))
            return { ok: false, error: res, summary: "failed" };
        return {
            ok: true,
            data: { path: path, result: res },
            summary: "updated"
        };
    }

    function _toolToggleSetting(args): var {
        const path = String(args?.path ?? "").trim();
        if (!path)
            return { ok: false, error: "path is required", summary: "missing path" };
        const res = String(SettingsRegistry.toggle(path));
        if (res.startsWith("error:"))
            return { ok: false, error: res, summary: "failed" };
        return {
            ok: true,
            data: { path: path, result: res },
            summary: "toggled"
        };
    }
}
