pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.style

Singleton {
    id: root

    Component {
        id: procComponent
        Process {}
    }

    Component {
        id: collectorComponent
        StdioCollector {}
    }

    property bool visible: false
    readonly property bool excludeFromBarOverlay: true
    property var history: []
    property string draftText: ""
    property var pendingAttachments: []
    property string streamedAnswer: ""
    property string displayedAnswer: ""
    property bool isStreaming: false
    property bool awaitingFirstToken: false
    property bool hasError: false
    property string errorText: ""

    property var activeToolSteps: []
    property string turnLead: ""
    property var activeCitations: []
    readonly property var visibleHistory: history.filter(h => !h.hidden)
    property var turnIdentity: ({})

    readonly property int maxAttachments: 5

    property int _parsedLength: 0
    property string _streamBuffer: ""
    property string _pendingSubmitText: ""
    property var _pendingSubmitAttachments: []
    property bool _resendOnly: false
    property var _activeXhr: null
    property int _toolRound: 0
    readonly property int _maxToolRounds: 5
    property bool _forceFallbackSearch: false
    property bool _usedNativeSearch: false
    property bool _retriedFromNativeSearch: false
    property var _nativeSearchBlocked: ({})
    property var _activeCfg: null
    property string _activeProviderKey: ""
    property var _pendingToolCalls: []
    property var _activeToolCancel: null

    readonly property var _mimeByExt: ({
            png: "image/png",
            jpg: "image/jpeg",
            jpeg: "image/jpeg",
            webp: "image/webp",
            gif: "image/gif",
            bmp: "image/bmp"
        })

    readonly property var _shapeNames: ["circle", "square", "slanted", "arch", "fan", "arrow", "semiCircle", "oval", "pill", "triangle", "diamond", "clamShell", "pentagon", "gem", "sunny", "verySunny", "cookie4", "cookie6", "cookie7", "cookie9", "cookie12", "ghostish", "clover4", "clover8", "burst", "softBurst", "boom", "softBoom", "flower", "puffy", "puffyDiamond", "pixelCircle", "pixelTriangle", "bun", "heart"]

    function shapeFor(key: string): string {
        const s = String(key ?? "");
        let h = 0;
        for (let i = 0; i < s.length; i++)
            h = (h * 31 + s.charCodeAt(i)) | 0;
        return root._shapeNames[Math.abs(h) % root._shapeNames.length];
    }

    function identityFor(providerKey): var {
        const key = (providerKey && Config.aiAssistant.providers[providerKey]) ? providerKey : Config.aiAssistant.provider;
        const cfg = Config.aiAssistant.providers[key] ?? {};
        const name = Config.providerLabel(key);
        const model = String(cfg.model ?? "").trim();
        const norm = s => String(s).toLowerCase().replace(/[\s\-_.]+/g, "");
        return {
            provider: key,
            providerName: name,
            model: model,
            displayName: (model === "" || norm(model) === norm(name)) ? name : (name + " · " + model),
            shape: root.shapeFor(key)
        };
    }

    function _resetStreamState(): void {
        root.streamedAnswer = "";
        root.displayedAnswer = "";
        root.awaitingFirstToken = true;
        root._parsedLength = 0;
        root._streamBuffer = "";
        root._pendingToolCalls = [];
    }

    function joinText(a: string, b: string): string {
        return [a, b].filter(Boolean).join("\n\n");
    }

    function _cancelDanglingCalls(): bool {
        const last = root.history[root.history.length - 1];
        if (!last || !Array.isArray(last.toolCalls))
            return false;
        root.history = root.history.concat([{
                role: "tool",
                toolResults: last.toolCalls.map(c => ({
                            id: c.id,
                            name: c.name,
                            ok: false,
                            content: '{"error":"cancelled by the user"}'
                        })),
                hidden: true
            }]);
        return true;
    }

    function _clearActiveTurn(): void {
        root.turnLead = "";
        root.isStreaming = false;
        root.awaitingFirstToken = false;
        root.activeToolSteps = [];
        root.activeCitations = [];
        root._pendingToolCalls = [];
    }

    function _assistantEntry(fields): var {
        return Object.assign({
            role: "model",
            text: "",
            toolSteps: [],
            citations: []
        }, root.turnIdentity, fields);
    }

    function currentProviderSupportsVision(): bool {
        return Config.aiAssistant.providers[Config.aiAssistant.provider]?.supportsVision === true;
    }

    function _runProc(command, onOutput): void {
        const proc = procComponent.createObject(root);
        proc.command = command;
        if (onOutput) {
            const collector = collectorComponent.createObject(proc);
            proc.stdout = collector;
            collector.streamFinished.connect(() => {
                const text = collector.text;
                proc.destroy();
                onOutput(text);
            });
        } else {
            proc.onExited.connect(() => proc.destroy());
        }
        proc.running = true;
    }

    function attachFileFromUrl(url: var): void {
        if (root.pendingAttachments.length >= root.maxAttachments)
            return;
        const path = decodeURIComponent(url.toString().replace(/^file:\/\//, ""));
        const name = path.split("/").pop();
        const ext = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        const mimeType = root._mimeByExt[ext];

        if (mimeType && !root.currentProviderSupportsVision()) {
            root.hasError = true;
            root.errorText = Localization.t("aiAssistant.provider_lacks_vision");
            return;
        }

        const cmd = mimeType ? ["base64", "-w0", path] : ["head", "-c", "200000", path];
        root._runProc(cmd, text => {
            if (text.trim() === "" || root.pendingAttachments.length >= root.maxAttachments)
                return;
            const attachment = mimeType ? {
                kind: "image",
                name: name,
                mimeType: mimeType,
                base64: text.trim()
            } : {
                kind: "file",
                name: name,
                textContent: text
            };
            root.pendingAttachments = root.pendingAttachments.concat([attachment]);
        });
    }

    function removeAttachment(index: int): void {
        const list = root.pendingAttachments.slice();
        if (index < 0 || index >= list.length)
            return;
        list.splice(index, 1);
        root.pendingAttachments = list;
    }

    function clearAttachments(): void {
        root.pendingAttachments = [];
    }

    signal responseFinished

    property var sentPrompts: []
    property string selectedText: ""
    property var _selectionOwner: null

    function reportSelection(owner: var, text: string): void {
        if (text === "") {
            if (root._selectionOwner === owner) {
                root._selectionOwner = null;
                root.selectedText = "";
            }
            return;
        }
        const prev = root._selectionOwner;
        root._selectionOwner = owner;
        root.selectedText = text;
        if (prev && prev !== owner)
            prev.deselect();
    }

    function copyText(text: string): void {
        root._runProc(["wl-copy", text], null);
    }

    function copyLastAnswer(): void {
        const last = root.visibleHistory.slice().reverse().find(h => h.role === "model");
        if (last)
            root.copyText(root.joinText(last.lead, last.text));
    }

    function setProvider(key: string): bool {
        if (Config.aiAssistant.providers[key] === undefined)
            return false;
        Config.update({
            aiAssistant: Object.assign({}, Config.aiAssistant, {
                provider: key
            })
        });
        return true;
    }

    function pasteClipboardImage(): void {
        if (root.pendingAttachments.length >= root.maxAttachments)
            return;
        root._runProc(["bash", "-c", 't=$(wl-paste -l 2>/dev/null | grep -m1 "^image/") || exit 0; echo "$t"; wl-paste -t "$t" | base64 -w0'], text => {
            const nl = text.indexOf("\n");
            const mime = nl > 0 ? text.slice(0, nl).trim() : "";
            const data = nl > 0 ? text.slice(nl + 1).trim() : "";
            if (mime === "" || data === "")
                return;
            if (!root.currentProviderSupportsVision()) {
                root.hasError = true;
                root.errorText = Localization.t("aiAssistant.provider_lacks_vision");
                return;
            }
            if (root.pendingAttachments.length < root.maxAttachments)
                root.pendingAttachments = root.pendingAttachments.concat([{
                        kind: "image",
                        name: "clipboard." + mime.split("/")[1],
                        mimeType: mime,
                        base64: data
                    }]);
        });
    }

    onVisibleChanged: visible ? PanelService.opened(root) : PanelService.closed(root)

    property var screenShots: ({})
    readonly property bool hasScreenAttachment: pendingAttachments.some(a => a.isScreenAttachment === true)

    function open(): void {
        if (root.visible)
            return;
        root.visible = true;
        root._captureAllScreens();
    }

    function _captureAllScreens(): void {
        root.screenShots = {};
        const screens = Quickshell.screens ?? [];
        for (const scr of screens) {
            const name = scr.name;
            root._runProc(["bash", "-c", "grim -o '" + name.replace(/'/g, "'\\''") + "' - | base64 -w0"], text => {
                if (text.trim() !== "") {
                    const shots = Object.assign({}, root.screenShots);
                    shots[name] = {
                        mimeType: "image/png",
                        base64: text.trim()
                    };
                    root.screenShots = shots;
                }
            });
        }
    }

    function attachScreenshot(screenName: string): void {
        const shot = root.screenShots[screenName];
        if (!shot || root.pendingAttachments.length >= root.maxAttachments)
            return;
        if (!root.currentProviderSupportsVision()) {
            root.hasError = true;
            root.errorText = Localization.t("aiAssistant.provider_lacks_vision");
            return;
        }
        root.pendingAttachments = root.pendingAttachments.concat([{
                kind: "image",
                name: "screen.png",
                mimeType: shot.mimeType,
                base64: shot.base64,
                isScreenAttachment: true
            }]);
    }

    function close(): void {
        root.visible = false;
    }

    function stop(): void {
        const xhr = root._activeXhr;
        root._activeXhr = null;
        if (xhr)
            xhr.abort();
        const cancelTools = root._activeToolCancel;
        root._activeToolCancel = null;
        if (cancelTools)
            cancelTools();
        if (root.isStreaming) {
            _displayFlushTimer.stop();
            let partial = root.awaitingFirstToken ? "" : root.streamedAnswer;
            if (root._cancelDanglingCalls()) {
                root.turnLead = root.joinText(root.turnLead, partial);
                partial = "";
            }
            if (partial === "" && root.turnLead === "" && root.activeToolSteps.length === 0) {
                let lastVisibleIdx = root.history.length - 1;
                while (lastVisibleIdx >= 0 && root.history[lastVisibleIdx].hidden)
                    lastVisibleIdx--;
                if (lastVisibleIdx >= 0 && root.history[lastVisibleIdx].role === "user")
                    root.history = root.history.slice(0, lastVisibleIdx);
            } else {
                root.displayedAnswer = partial;
                root.history = root.history.concat([root._assistantEntry({
                            text: partial,
                            lead: root.turnLead,
                            toolSteps: root.activeToolSteps.map(s => s.status === "running" ? Object.assign({}, s, {
                                            status: "error",
                                            summary: "cancelled"
                                        }) : s),
                            citations: root.activeCitations.slice(),
                            _skipEntranceAnim: true
                        })]);
            }
        }
        root._clearActiveTurn();
    }

    function clearHistory(): void {
        root.stop();
        root.history = [];
        root.streamedAnswer = "";
        root.displayedAnswer = "";
        root.hasError = false;
        root.errorText = "";
        root.pendingAttachments = [];
        root._toolRound = 0;
        root._forceFallbackSearch = false;
        root._usedNativeSearch = false;
        root._activeCfg = null;
        root.turnIdentity = root.identityFor(Config.aiAssistant.provider);
        root._activeToolCancel = null;
    }

    function toggle(): void {
        if (root.visible)
            root.close();
        else
            root.open();
    }

    Timer {
        id: _retryTimer
        interval: 150
        onTriggered: root._trySubmit()
    }

    function submit(text: string): void {
        const trimmed = text.trim();
        if ((trimmed === "" && root.pendingAttachments.length === 0) || root.isStreaming)
            return;
        root._resendOnly = false;
        if (trimmed !== "" && root.sentPrompts[root.sentPrompts.length - 1] !== trimmed)
            root.sentPrompts = root.sentPrompts.concat([trimmed]);
        root._pendingSubmitText = trimmed;
        root._pendingSubmitAttachments = root.pendingAttachments;
        root.pendingAttachments = [];
        root._trySubmit();
    }

    readonly property bool canRetry: !isStreaming && hasError && visibleHistory.length > 0 && visibleHistory[visibleHistory.length - 1]?.role === "user"

    readonly property bool canRegenerate: !isStreaming && visibleHistory.length > 0 && (visibleHistory[visibleHistory.length - 1].role === "model" ? visibleHistory.length > 1 : hasError)

    function regenerate(): void {
        if (!root.canRegenerate)
            return;
        let idx = root.history.length - 1;
        while (idx >= 0 && root.history[idx].role !== "user")
            idx--;
        if (idx < 0)
            return;
        root.history = root.history.slice(0, idx + 1);
        root.streamedAnswer = "";
        root.displayedAnswer = "";
        root._resendOnly = true;
        root._pendingSubmitText = root.history[root.history.length - 1].text ?? "";
        root._pendingSubmitAttachments = [];
        root._trySubmit();
    }

    function retry(): void {
        root.regenerate();
    }

    function _trySubmit(): void {
        const providerKey = Config.aiAssistant.provider;
        root.turnIdentity = root.identityFor(providerKey);
        const cfg = Config.aiAssistant.providers[providerKey];
        if (!cfg) {
            root.hasError = true;
            root.errorText = Localization.t("aiAssistant.unknown_provider").arg(providerKey);
            return;
        }
        if (cfg.requiresAuth && !Secrets.ready) {
            _retryTimer.restart();
            return;
        }

        const resendOnly = root._resendOnly;
        root._resendOnly = false;

        const text = root._pendingSubmitText;
        const attachments = root._pendingSubmitAttachments.filter(a => a.kind === "file" || cfg.supportsVision === true);
        root._pendingSubmitText = "";
        root._pendingSubmitAttachments = [];

        if (!resendOnly)
            root.history = root.history.concat([{
                    role: "user",
                    text: text,
                    attachments: attachments
                }]);
        root._resetStreamState();
        root.hasError = false;
        root.errorText = "";
        root._toolRound = 0;
        const blockKey = providerKey + "|" + (cfg.model ?? "");
        root._activeProviderKey = blockKey;
        root._forceFallbackSearch = (cfg.webSearchMode ?? "auto") === "auto" && root._nativeSearchBlocked[blockKey] === true;
        root._usedNativeSearch = false;
        root._retriedFromNativeSearch = false;
        root._activeCfg = cfg;
        root._activeToolCancel = null;
        root.activeToolSteps = [];
        root.activeCitations = [];
        root.turnLead = "";
        root.isStreaming = true;

        root._dispatch(cfg);
    }

    function _resolveSystemPrompt(hasTools: bool): string {
        let template = (Config.aiAssistant.systemPrompt ?? "").trim();
        if (hasTools)
            template += (template ? "\n\n" : "") + "When you need several independent tool calls, request them all in the same reply.";
        if (template === "")
            return "";
        const vars = {
            time: Qt.formatTime(new Date(), "h:mm AP"),
            date: Qt.formatDate(new Date(), "dddd, MMMM d"),
            compositor: SystemInfo.compositor,
            distro: SystemInfo.distroName,
            user: Quickshell.env("USER") ?? "user"
        };
        return template.replace(/\{(\w+)\}/g, (match, key) => vars[key] !== undefined ? vars[key] : match);
    }

    function _effectiveTextForTurn(h): string {
        let text = h.text ?? "";
        const files = (h.attachments ?? []).filter(a => a.kind === "file");
        files.forEach((f, i) => {
            text += (text ? "\n\n" : "") + "[BEGIN PASTED FILE " + (i + 1) + ": " + f.name + "]\n" + f.textContent + "\n[END PASTED FILE " + (i + 1) + "]";
        });
        return text;
    }

    function _dispatch(cfg): void {
        switch (cfg.apiType) {
        case "gemini":
            root._requestGemini(cfg);
            break;
        case "openai":
            root._requestOpenAi(cfg);
            break;
        case "ollama":
            root._requestOllama(cfg);
            break;
        default:
            root._fail(Localization.t("aiAssistant.unsupported_provider_type").arg(cfg.apiType));
        }
    }

    function _resolveAuthKey(cfg): var {
        if (!cfg.requiresAuth)
            return "";
        const providerKey = root.turnIdentity.provider || Config.aiAssistant.provider;
        const key = Secrets.get(providerKey);
        if (key === "") {
            root._fail(Localization.t("aiAssistant.no_api_key").arg(providerKey));
            return null;
        }
        return key;
    }

    function _sendJsonPost(url, authHeader, authValue, body, onReadyStateChange): void {
        const xhr = new XMLHttpRequest();
        root._activeXhr = xhr;
        xhr.onreadystatechange = () => onReadyStateChange(xhr);
        xhr.open("POST", url);
        xhr.setRequestHeader("Content-Type", "application/json");
        if (authHeader && authValue)
            xhr.setRequestHeader(authHeader, authValue);
        xhr.send(JSON.stringify(body));
    }

    function _buildChatMessages(ollamaFormat, hasTools): var {
        const messages = [];
        for (const h of root.history) {
            if (h.role === "tool") {
                for (const r of (h.toolResults ?? [])) {
                    messages.push({
                        role: "tool",
                        tool_call_id: r.id,
                        name: r.name,
                        content: typeof r.content === "string" ? r.content : JSON.stringify(r.content ?? "")
                    });
                }
                continue;
            }
            if (h.role === "model" && Array.isArray(h.toolCalls)) {
                messages.push({
                    role: "assistant",
                    content: ollamaFormat ? (h.text ?? "") : (h.text || null),
                    tool_calls: h.toolCalls.map(tc => ({
                        id: tc.id,
                        type: "function",
                        function: {
                            name: tc.name,
                            arguments: ollamaFormat ? (tc.args ?? {}) : JSON.stringify(tc.args ?? {})
                        }
                    }))
                });
                continue;
            }
            const text = root._effectiveTextForTurn(h);
            const images = (h.attachments ?? []).filter(a => a.kind === "image");
            const role = h.role === "model" ? "assistant" : "user";
            if (ollamaFormat) {
                const msg = { role: role, content: text };
                if (images.length > 0)
                    msg.images = images.map(a => a.base64);
                messages.push(msg);
            } else if (images.length > 0) {
                const content = text ? [{ type: "text", text: text }] : [];
                for (const img of images)
                    content.push({ type: "image_url", image_url: { url: "data:" + img.mimeType + ";base64," + img.base64 } });
                messages.push({ role: role, content: content });
            } else {
                messages.push({ role: role, content: text });
            }
        }
        const systemPrompt = root._resolveSystemPrompt(hasTools);
        if (systemPrompt)
            messages.unshift({ role: "system", content: systemPrompt });
        return messages;
    }

    function _safeJsonObj(content) {
        if (content && typeof content === "object" && !Array.isArray(content))
            return content;
        try {
            const parsed = JSON.parse(content);
            if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
                return parsed;
            return { result: parsed };
        } catch (e) {
            return { result: String(content ?? "") };
        }
    }

    function _addCitation(title, url): void {
        if (!url || typeof url !== "string")
            return;
        const cleanUrl = url.trim();
        if (cleanUrl === "" || root.activeCitations.some(c => c.url === cleanUrl))
            return;
        const cleanTitle = (title && String(title).trim() !== "") ? String(title).trim() : cleanUrl;
        const hostMatch = /^https?:\/\/(?:www\.)?([^\/?#]+)/i.exec(cleanUrl);
        const label = (cleanTitle !== cleanUrl) ? cleanTitle : (hostMatch ? hostMatch[1] : cleanUrl);
        root.activeCitations = root.activeCitations.concat([{
            title: cleanTitle,
            label: label,
            url: cleanUrl
        }]);
    }

    function _requestGemini(cfg): void {
        const key = root._resolveAuthKey(cfg);
        if (key === null)
            return;

        const search = AiTools.resolveWebSearch(cfg, root._forceFallbackSearch);
        const activeTools = AiTools.activeToolsFor(cfg, root._forceFallbackSearch);
        root._usedNativeSearch = (search.mode === "native");

        const contents = root.history.map(h => {
            if (h.role === "tool") {
                return {
                    role: "user",
                    parts: (h.toolResults ?? []).map(r => ({
                        functionResponse: {
                            name: r.name,
                            response: root._safeJsonObj(r.content)
                        }
                    }))
                };
            }
            const parts = [];
            const text = root._effectiveTextForTurn(h);
            if (text)
                parts.push({ text: text });
            for (const img of (h.attachments ?? []).filter(a => a.kind === "image"))
                parts.push({ inlineData: { mimeType: img.mimeType, data: img.base64 } });
            if (h.role === "model" && Array.isArray(h.toolCalls)) {
                for (const tc of h.toolCalls) {
                    const callPart = { functionCall: { name: tc.name, args: tc.args ?? {} } };
                    if (tc.thoughtSignature)
                        callPart.thoughtSignature = tc.thoughtSignature;
                    parts.push(callPart);
                }
            }
            return { role: h.role, parts: parts };
        }).filter(c => c.parts.length > 0);

        const systemPrompt = root._resolveSystemPrompt(activeTools.length > 0);
        const body = { contents: contents };
        if (systemPrompt)
            body.systemInstruction = { parts: [{ text: systemPrompt }] };
        const geminiTools = AiTools.toGeminiTools(activeTools, search.kind);
        if (geminiTools.length > 0)
            body.tools = geminiTools;

        root._sendJsonPost(
            cfg.endpoint + "/models/" + cfg.model + ":streamGenerateContent?alt=sse",
            "x-goog-api-key", key, body,
            xhr => root._handleSseProgress(xhr, root._consumeGeminiFrame)
        );
    }

    function _consumeGeminiFrame(json): void {
        const parts = json?.candidates?.[0]?.content?.parts ?? [];
        for (const part of parts) {
            if (part?.text && part.thought !== true)
                root._appendDelta(part.text);
            if (part?.functionCall) {
                root._pendingToolCalls.push({
                    id: "gemini_" + root._pendingToolCalls.length,
                    name: part.functionCall.name,
                    args: part.functionCall.args ?? {},
                    thoughtSignature: part.thoughtSignature ?? part.thought_signature ?? ""
                });
            }
        }
        const chunks = json?.candidates?.[0]?.groundingMetadata?.groundingChunks ?? [];
        for (const chunk of chunks) {
            if (chunk?.web?.uri)
                root._addCitation(chunk.web.title || chunk.web.uri, chunk.web.uri);
        }
    }

    function _requestOpenAi(cfg): void {
        const key = root._resolveAuthKey(cfg);
        if (key === null)
            return;

        const search = AiTools.resolveWebSearch(cfg, root._forceFallbackSearch);
        const activeTools = AiTools.activeToolsFor(cfg, root._forceFallbackSearch);
        root._usedNativeSearch = (search.mode === "native");

        const body = {
            model: cfg.model,
            messages: root._buildChatMessages(false, activeTools.length > 0),
            stream: true
        };
        const openAiTools = AiTools.toOpenAiTools(activeTools);
        if (openAiTools.length > 0)
            body.tools = openAiTools;
        if (search.kind === "openrouter_web")
            body.plugins = [{ id: "web" }];
        if (search.kind === "openai_search_preview")
            body.web_search_options = {};

        root._sendJsonPost(
            cfg.endpoint + "/chat/completions",
            "Authorization", key ? ("Bearer " + key) : "", body,
            xhr => root._handleSseProgress(xhr, root._consumeOpenAiFrame)
        );
    }

    function _consumeOpenAiFrame(json): void {
        const delta = json?.choices?.[0]?.delta;
        if (delta?.content)
            root._appendDelta(delta.content);
        if (Array.isArray(delta?.tool_calls)) {
            for (const tc of delta.tool_calls) {
                const idx = tc.index ?? 0;
                while (root._pendingToolCalls.length <= idx)
                    root._pendingToolCalls.push({ id: "", name: "", argumentsText: "" });
                const acc = root._pendingToolCalls[idx];
                if (tc.id)
                    acc.id = tc.id;
                if (tc.function?.name)
                    acc.name += tc.function.name;
                if (tc.function?.arguments)
                    acc.argumentsText += tc.function.arguments;
            }
        }
        const annotations = delta?.annotations ?? json?.choices?.[0]?.message?.annotations;
        if (Array.isArray(annotations)) {
            for (const ann of annotations) {
                const uc = ann?.url_citation ?? ann;
                if (uc?.url)
                    root._addCitation(uc.title || uc.url, uc.url);
            }
        }
        if (Array.isArray(json?.search_results)) {
            for (const sr of json.search_results) {
                if (sr?.url)
                    root._addCitation(sr.title || sr.url, sr.url);
            }
        }
        if (Array.isArray(json?.citations)) {
            for (const c of json.citations) {
                if (typeof c === "string")
                    root._addCitation(c, c);
                else if (c?.url)
                    root._addCitation(c.title || c.url, c.url);
            }
        }
    }

    function _requestOllama(cfg): void {
        const key = root._resolveAuthKey(cfg);
        if (key === null)
            return;

        const activeTools = AiTools.activeToolsFor(cfg, root._forceFallbackSearch);
        root._usedNativeSearch = false;

        const body = {
            model: cfg.model,
            messages: root._buildChatMessages(true, activeTools.length > 0),
            stream: true
        };
        const ollamaTools = AiTools.toOpenAiTools(activeTools);
        if (ollamaTools.length > 0)
            body.tools = ollamaTools;

        root._sendJsonPost(
            cfg.endpoint + "/api/chat",
            "Authorization", key ? ("Bearer " + key) : "", body,
            xhr => root._handleNdjsonProgress(xhr)
        );
    }

    function _drainBuffer(xhr, delimiter) {
        const newSlice = xhr.responseText.substring(root._parsedLength);
        root._parsedLength = xhr.responseText.length;
        if (newSlice !== "")
            root._streamBuffer += newSlice.replace(/\r\n/g, "\n");

        const parts = root._streamBuffer.split(delimiter);
        root._streamBuffer = parts.pop() ?? "";

        const isDone = xhr.readyState === XMLHttpRequest.DONE;
        if (isDone && root._streamBuffer.trim() !== "") {
            parts.push(root._streamBuffer);
            root._streamBuffer = "";
        }

        return { parts: parts, isDone: isDone };
    }

    function _handleSseProgress(xhr, consumeFrame): void {
        if (xhr !== root._activeXhr)
            return;
        const drained = root._drainBuffer(xhr, "\n\n");
        root._consumeSseFrames(drained.parts, consumeFrame);

        if (drained.isDone) {
            if (xhr.status === 200) {
                if (root._retriedFromNativeSearch) {
                    const blocked = Object.assign({}, root._nativeSearchBlocked);
                    blocked[root._activeProviderKey] = true;
                    root._nativeSearchBlocked = blocked;
                    root._retriedFromNativeSearch = false;
                }
                root._finishStream();
            } else {
                console.log("AiAssistantService: HTTP", xhr.status, (xhr.responseText ?? "").slice(0, 500));
                const retryableNative = xhr.status !== 401
                    && root._usedNativeSearch
                    && !root._forceFallbackSearch
                    && (root._activeCfg?.webSearchMode ?? "auto") === "auto";
                if (retryableNative) {
                    console.log("AiAssistantService: native web search failed with HTTP", xhr.status, "- retrying with fallback web_search tool");
                    root._activeXhr = null;
                    _displayFlushTimer.stop();
                    root._forceFallbackSearch = true;
                    root._retriedFromNativeSearch = true;
                    root._usedNativeSearch = false;
                    root._resetStreamState();
                    root._dispatch(root._activeCfg);
                } else {
                    root._fail(root._shortErrorMessage(xhr.status, xhr.responseText));
                }
            }
        }
    }

    function _appendDelta(delta: string): void {
        if (delta === "")
            return;
        if (root.awaitingFirstToken) {
            root.streamedAnswer = delta;
            root.displayedAnswer = delta;
            root.awaitingFirstToken = false;
        } else {
            root.streamedAnswer += delta;
            if (!_displayFlushTimer.running)
                _displayFlushTimer.start();
        }
    }

    Timer {
        id: _displayFlushTimer
        interval: 200
        repeat: true
        onTriggered: {
            if (root.displayedAnswer === root.streamedAnswer) {
                stop();
                return;
            }
            root.displayedAnswer = root.streamedAnswer;
        }
    }

    function _consumeSseFrames(frames, consumeFrame): void {
        for (const frame of frames) {
            const line = frame.trim();
            if (!line.startsWith("data:"))
                continue;
            const payload = line.slice(5).trim();
            if (payload === "[DONE]")
                continue;
            try {
                const json = JSON.parse(payload);
                consumeFrame(json);
            } catch (e) {
                console.log("AiAssistantService: SSE parse error:", e, payload);
            }
        }
    }

    function _handleNdjsonProgress(xhr): void {
        if (xhr !== root._activeXhr)
            return;
        const drained = root._drainBuffer(xhr, "\n");
        const sawDone = root._consumeNdjsonLines(drained.parts);

        if (drained.isDone) {
            if (xhr.status === 200)
                root._finishStream();
            else
                root._fail(root._shortErrorMessage(xhr.status, xhr.responseText));
        } else if (sawDone) {
            root._finishStream();
        }
    }

    function _consumeNdjsonLines(lines): bool {
        let sawDone = false;
        for (const line of lines) {
            if (line.trim() === "")
                continue;
            try {
                const json = JSON.parse(line);
                root._appendDelta(json?.message?.content ?? "");
                if (Array.isArray(json?.message?.tool_calls)) {
                    for (const tc of json.message.tool_calls) {
                        let args = tc.function?.arguments ?? {};
                        if (typeof args === "string") {
                            try {
                                args = JSON.parse(args);
                            } catch (e) {
                                args = {};
                            }
                        }
                        root._pendingToolCalls.push({
                            id: tc.id || ("ollama_" + root._pendingToolCalls.length),
                            name: tc.function?.name ?? "",
                            args: args
                        });
                    }
                }
                if (json?.done === true)
                    sawDone = true;
            } catch (e) {
                console.log("AiAssistantService: NDJSON parse error:", e, line);
            }
        }
        return sawDone;
    }

    function _finishStream(): void {
        root._activeXhr = null;
        if (!root.isStreaming)
            return;
        _displayFlushTimer.stop();

        const calls = [];
        for (let i = 0; i < root._pendingToolCalls.length; i++) {
            const tc = root._pendingToolCalls[i];
            if (!tc || !tc.name)
                continue;
            let args = tc.args;
            if (args === undefined) {
                args = {};
                if (typeof tc.argumentsText === "string" && tc.argumentsText.trim() !== "") {
                    try {
                        args = JSON.parse(tc.argumentsText);
                    } catch (e) {
                        args = {};
                    }
                }
            }
            calls.push({
                id: tc.id || ("call_" + i),
                name: tc.name,
                args: args ?? {},
                thoughtSignature: tc.thoughtSignature ?? ""
            });
        }
        root._pendingToolCalls = [];

        if (calls.length > 0 && root._toolRound < root._maxToolRounds) {
            root.history = root.history.concat([{
                    role: "model",
                    text: root.awaitingFirstToken ? "" : root.streamedAnswer,
                    toolCalls: calls,
                    hidden: true
                }]);

            const allowedNames = AiTools.activeToolsFor(root._activeCfg, root._forceFallbackSearch).map(t => t.name);

            let batchFinished = false;
            const cancelFn = AiTools.executeBatch(calls, allowedNames, {
                onStepAdd: step => {
                    if (!root.isStreaming || batchFinished)
                        return -1;
                    const idx = root.activeToolSteps.length;
                    root.activeToolSteps = root.activeToolSteps.concat([step]);
                    return idx;
                },
                onStepUpdate: (stepIdx, patch) => {
                    if (!root.isStreaming || batchFinished)
                        return;
                    if (stepIdx >= 0 && stepIdx < root.activeToolSteps.length) {
                        const updated = root.activeToolSteps.slice();
                        updated[stepIdx] = Object.assign({}, updated[stepIdx], patch);
                        root.activeToolSteps = updated;
                    }
                },
                onCitations: list => {
                    if (!root.isStreaming || batchFinished || !Array.isArray(list))
                        return;
                    for (const c of list)
                        root._addCitation(c.title, c.url);
                }
            }, results => {
                batchFinished = true;
                root._activeToolCancel = null;
                if (!root.isStreaming)
                    return;
                root.history = root.history.concat([{
                        role: "tool",
                        toolResults: results ?? [],
                        hidden: true
                    }]);
                root._toolRound += 1;
                root.turnLead = root.joinText(root.turnLead, root.awaitingFirstToken ? "" : root.streamedAnswer);
                root._resetStreamState();
                root._dispatch(root._activeCfg);
            });
            if (!batchFinished && root.isStreaming)
                root._activeToolCancel = cancelFn;
            return;
        }

        const wasVisible = !root.awaitingFirstToken || root.activeToolSteps.length > 0;
        let finalText = root.awaitingFirstToken ? "" : root.streamedAnswer;
        if (calls.length > 0)
            finalText = root.joinText(finalText, Localization.t("aiAssistant.tool_limit"));
        root.streamedAnswer = finalText;
        root.displayedAnswer = finalText;
        root.history = root.history.concat([root._assistantEntry({
                    text: finalText,
                    lead: root.turnLead,
                    toolSteps: root.activeToolSteps.slice(),
                    citations: root.activeCitations.slice(),
                    _skipEntranceAnim: wasVisible
                })]);
        root._clearActiveTurn();

        if (Config.aiAssistant.notifyOnFinish)
            root._notify(Localization.t("aiAssistant.notify_summary"), finalText.length > 120 ? finalText.slice(0, 120) + "..." : finalText);

        root.responseFinished();
    }

    function _fail(message: string): void {
        root._activeXhr = null;
        if (!root.isStreaming)
            return;
        root._clearActiveTurn();
        root.hasError = true;
        root.errorText = message;
    }

    function _notify(summary: string, body: string): void {
        root._runProc(["notify-send", "-u", "normal", "-a", "QuickShell", "-t", "5000", summary, body], null);
    }

    readonly property var _apiStatusMessages: ({
            INVALID_ARGUMENT: "Invalid request, check the prompt or key format",
            FAILED_PRECONDITION: "Free tier unavailable in your region, enable billing",
            PERMISSION_DENIED: "Invalid or unauthorized API key",
            NOT_FOUND: "Model not found",
            RESOURCE_EXHAUSTED: "Rate limit hit, wait a bit and try again",
            INTERNAL: "Server error, try again",
            UNAVAILABLE: "Server is overloaded, try again shortly",
            DEADLINE_EXCEEDED: "Request timed out, try again"
        })

    readonly property var _httpStatusMessages: ({
            400: "Invalid request",
            401: "Invalid API key",
            403: "Invalid or unauthorized API key",
            404: "Model not found",
            429: "Rate limit hit, wait a bit and try again",
            500: "Server error, try again",
            503: "Server is overloaded, try again shortly",
            504: "Request timed out, try again"
        })

    function _shortErrorMessage(status, bodyText): string {
        let apiStatus = "";
        try {
            apiStatus = JSON.parse(bodyText)?.error?.status ?? "";
        } catch (e) {}
        return root._apiStatusMessages[apiStatus] ?? root._httpStatusMessages[status] ?? Localization.t("aiAssistant.request_failed").arg(status);
    }
}
