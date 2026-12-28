pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string backend: ""
    property bool ready: false

    readonly property string _path: Quickshell.env("HOME") + "/.local/share/israshell/secrets.enc"
    readonly property string _marker: Quickshell.env("HOME") + "/.local/share/israshell/secrets.keyring"
    readonly property string _script: Quickshell.shellDir + "/scripts/secrets.sh"
    property bool writable: true

    property var _values: ({})
    property var _preloadOps: []
    property bool _writeQueued: false
    property bool _writing: false
    property var _writeStdin: null
    property bool _dropLegacyAfterWrite: false

    function _utf8Length(s: string): int {
        return unescape(encodeURIComponent(s)).length;
    }

    function get(key: string): string {
        return _values[key] ?? "";
    }

    function set(key: string, value: string): void {
        _values = Object.assign({}, _values, { [key]: value });
        if (!ready)
            _preloadOps = _preloadOps.concat([{ key: key, value: value }]);
        else
            _queueWrite();
    }

    function remove(key: string): void {
        const next = Object.assign({}, _values);
        delete next[key];
        _values = next;
        if (!ready)
            _preloadOps = _preloadOps.concat([{ key: key, value: null }]);
        else
            _queueWrite();
    }

    Component.onCompleted: probeProc.running = true

    Process {
        id: probeProc
        command: ["sh", root._script, "probe", root._marker]
        onExited: (code, _) => {
            if (code === 3) {
                root._failClosed("keyring unavailable");
                return;
            }
            root.backend = code === 0 ? "keyring" : "file";
            if (root.backend === "keyring")
                root._loadKeyring();
            else
                root._readFileBackend(values => root._finishLoad(values));
        }
    }

    function _loadKeyring(): void {
        _runRead(["sh", root._script, "read-keyring", root._marker], (code, out) => {
            if (code !== 0) {
                _failClosed("keyring read failed (" + code + ")");
                return;
            }
            const text = out.trim();
            if (text !== "") {
                const parsed = _parse(text);
                if (parsed)
                    _finishLoad(parsed);
                else
                    _failClosed("keyring entry is not valid");
                return;
            }
            _readFileBackend(values => {
                const migrate = Object.keys(values).length > 0;
                _finishLoad(values);
                if (migrate) {
                    root._dropLegacyAfterWrite = true;
                    _queueWrite();
                }
            });
        });
    }

    function _readFileBackend(cb): void {
        _runRead(["sh", root._script, "read-file", root._path], (code, out) => {
            const text = out.trim();
            const parsed = code !== 0 ? null : (text === "" ? {} : _parse(text));
            if (parsed)
                cb(parsed);
            else
                _failClosed("could not read " + root._path);
        });
    }

    function _parse(text): var {
        try {
            const parsed = JSON.parse(text);
            if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
                return parsed;
        } catch (e) {
            console.log("Secrets: parse failed:", e);
        }
        return null;
    }

    function _failClosed(reason: string): void {
        console.warn("Secrets: not writing this session:", reason);
        root.writable = false;
        root._finishLoad({});
    }

    function _finishLoad(values): void {
        const merged = Object.assign({}, values);
        for (const op of root._preloadOps) {
            if (op.value === null)
                delete merged[op.key];
            else
                merged[op.key] = op.value;
        }
        const hadPreload = root._preloadOps.length > 0;
        root._preloadOps = [];
        root._values = merged;
        root.ready = true;
        if (hadPreload)
            _queueWrite();
    }

    function _runRead(command, cb): void {
        readProc.cb = cb;
        readProc.outText = "";
        readProc.exitCode = 0;
        readProc.pending = 2;
        readProc.running = false;
        readProc.command = command;
        readProc.running = true;
    }

    Process {
        id: readProc
        property var cb: null
        property string outText: ""
        property int exitCode: 0
        property int pending: 0

        function _partDone(): void {
            if (--pending > 0 || !cb)
                return;
            const fn = cb;
            cb = null;
            fn(exitCode, outText);
        }

        stdout: StdioCollector {
            onStreamFinished: {
                readProc.outText = this.text;
                readProc._partDone();
            }
        }
        onExited: (code, _) => {
            readProc.exitCode = code;
            readProc._partDone();
        }
    }

    Timer {
        id: writeDebouncer
        interval: 300
        onTriggered: root._flushWrite()
    }

    function _queueWrite(): void {
        if (!root.writable) {
            Quickshell.execDetached(["notify-send", "-a", "QuickShell", "isra", "API keys could not be loaded, so this change was not saved. Unlock your keyring and restart the shell."]);
            return;
        }
        root._writeQueued = true;
        if (!root._writing)
            writeDebouncer.restart();
    }

    function _flushWrite(): void {
        if (root._writing || !root._writeQueued)
            return;
        root._writeQueued = false;
        root._writing = true;

        const payload = JSON.stringify(root._values);
        const byteLen = String(root._utf8Length(payload));
        writeProc.running = false;
        root._writeStdin = null;

        const keyring = root.backend === "keyring";
        writeProc.command = ["sh", root._script, keyring ? "write-keyring" : "write-file", keyring ? root._marker : root._path, byteLen];
        root._writeStdin = payload;
        writeProc.running = true;
    }

    Process {
        id: writeProc
        stdinEnabled: true
        onStarted: if (root._writeStdin !== null) writeProc.write(root._writeStdin)
        onExited: (code, _) => {
            root._writing = false;
            if (code !== 0) {
                console.log("Secrets: write failed with exit code", code);
            } else if (root._dropLegacyAfterWrite) {
                root._dropLegacyAfterWrite = false;
                cleanupProc.running = true;
            }
            if (root._writeQueued)
                root._flushWrite();
        }
    }

    Process {
        id: cleanupProc
        command: ["rm", "-f", root._path]
    }
}
