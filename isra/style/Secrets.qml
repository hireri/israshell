pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string backend: ""
    readonly property string _path: Quickshell.env("HOME") + "/.local/share/israshell/secrets.enc"

    property var _values: ({})
    property bool ready: false

    property var _preloadOps: []
    property bool _writeQueued: false
    property bool _writing: false
    property var _writeStdin: null
    property bool _dropLegacyAfterWrite: false

    property string _readOut: ""
    property int _readExit: 0
    property bool _readExited: false
    property bool _readStreamDone: false
    property var _readCb: null

    // Byte length of the UTF-8 encoding, so shell writers can use `head -c N`
    // instead of waiting for EOF on the (never-closed) process stdin.
    function _utf8Length(s: string): int {
        let n = 0;
        for (let i = 0; i < s.length; i++) {
            const c = s.charCodeAt(i);
            if (c < 0x80)
                n += 1;
            else if (c < 0x800)
                n += 2;
            else if (c >= 0xd800 && c <= 0xdbff) {
                n += 4;
                i += 1;
            } else
                n += 3;
        }
        return n;
    }

    function get(key: string): string {
        return _values[key] ?? "";
    }

    function set(key: string, value: string): void {
        _values = Object.assign({}, _values, { [key]: value });
        if (!ready) {
            _preloadOps = _preloadOps.concat([{ key: key, value: value }]);
            return;
        }
        _queueWrite();
    }

    function remove(key: string): void {
        const next = Object.assign({}, _values);
        delete next[key];
        _values = next;
        if (!ready) {
            _preloadOps = _preloadOps.concat([{ key: key, value: null }]);
            return;
        }
        _queueWrite();
    }

    Component.onCompleted: _probe()

    function _probe(): void {
        probeProc.running = false;
        probeProc.command = ["sh", "-c", "command -v secret-tool >/dev/null 2>&1 || exit 1; "
            + "printf probe | secret-tool store --label='IsraShell probe' service israshell-probe username probe >/dev/null 2>&1 || exit 1; "
            + "secret-tool clear service israshell-probe username probe >/dev/null 2>&1 || exit 1"];
        probeProc.running = true;
    }

    Process {
        id: probeProc
        onExited: (code, _) => {
            root.backend = code === 0 ? "keyring" : "file";
            if (root.backend === "keyring")
                root._loadKeyring();
            else
                root._loadFile();
        }
    }

    function _loadKeyring(): void {
        _runRead(["secret-tool", "lookup", "service", "israshell", "username", "secrets"], (code, out) => {
            const text = out.trim();
            if (code === 0 && text !== "") {
                _finishLoad(_parse(text));
                return;
            }
            _readFileBackend((values, hadFile) => {
                _finishLoad(values);
                if (hadFile) {
                    root._dropLegacyAfterWrite = true;
                    _queueWrite();
                }
            });
        });
    }

    function _loadFile(): void {
        _readFileBackend(values => _finishLoad(values));
    }

    function _readFileBackend(cb): void {
        _runRead(["sh", "-c", root._readScript(), "sh", root._path], (code, out) => {
            if (code !== 0) {
                console.log("Secrets: decrypt failed with exit code", code);
                cb({}, false);
                return;
            }
            const text = out.trim();
            if (text === "") {
                cb({}, false);
                return;
            }
            cb(_parse(text), true);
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
        return {};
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
        root._readCb = cb;
        root._readOut = "";
        root._readExit = 0;
        root._readExited = false;
        root._readStreamDone = false;
        readProc.running = false;
        readProc.command = command;
        readProc.running = true;
    }

    function _readMaybeDone(): void {
        if (!root._readExited || !root._readStreamDone)
            return;
        const cb = root._readCb;
        root._readCb = null;
        if (cb)
            cb(root._readExit, root._readOut);
    }

    Process {
        id: readProc
        stdout: StdioCollector {
            onStreamFinished: {
                root._readOut = this.text;
                root._readStreamDone = true;
                root._readMaybeDone();
            }
        }
        onExited: (code, _) => {
            root._readExit = code;
            root._readExited = true;
            root._readMaybeDone();
        }
    }

    Timer {
        id: writeDebouncer
        interval: 300
        onTriggered: root._drainWrite()
    }

    function _queueWrite(): void {
        root._writeQueued = true;
        if (root._writing)
            return;
        writeDebouncer.restart();
    }

    function _drainWrite(): void {
        if (root._writing || !root._writeQueued)
            return;
        root._writeQueued = false;
        _startWrite();
    }

    function _startWrite(): void {
        const payload = JSON.stringify(root._values);
        root._writing = true;
        writeProc.running = false;
        root._writeStdin = null;
        if (root.backend === "keyring") {
            if (payload === "{}") {
                writeProc.command = ["secret-tool", "clear", "service", "israshell", "username", "secrets"];
            } else {
                writeProc.command = ["sh", "-c", "head -c \"$1\" | secret-tool store --label='IsraShell secrets' service israshell username secrets", "sh", String(root._utf8Length(payload))];
                root._writeStdin = payload;
            }
        } else {
            writeProc.command = ["sh", "-c", root._writeScript(), "sh", root._path, String(root._utf8Length(payload))];
            root._writeStdin = payload;
        }
        writeProc.running = true;
    }

    Process {
        id: writeProc
        stdinEnabled: true
        onStarted: {
            if (root._writeStdin !== null)
                writeProc.write(root._writeStdin);
        }
        onExited: (code, _) => {
            root._writing = false;
            if (code !== 0) {
                console.log("Secrets: write failed with exit code", code);
            } else if (root._dropLegacyAfterWrite) {
                root._dropLegacyAfterWrite = false;
                cleanupProc.running = true;
            }
            if (root._writeQueued)
                root._drainWrite();
        }
    }

    Process {
        id: cleanupProc
        command: ["rm", "-f", root._path]
    }

    // Keep `${USER-}` so key derivation stays byte-identical when USER is unset.
    function _deriveKeyAssign(): string {
        return "k=$(MID=$(cat /etc/machine-id 2>/dev/null || cat /var/lib/dbus/machine-id 2>/dev/null || echo nomachineid); "
            + "printf '%s' \"$MID:${USER-}\" | openssl dgst -sha256 -binary | od -An -tx1 | tr -d ' \\n') || exit 3; "
            + "case \"$k\" in *[!0-9a-f]*|\"\") exit 3 ;; esac; "
            + "[ ${#k} -eq 64 ] || exit 3; "
            + "printf '%s' \"$k\" > \"$d/pass\"";
    }

    function _readScript(): string {
        return "set -u; "
            + "umask 077; "
            + "d=$(mktemp -d \"${TMPDIR:-/tmp}/israshell-secrets.XXXXXX\") || exit 2; "
            + "trap 'rm -rf \"$d\"' EXIT; "
            + "if [ ! -f \"$1\" ]; then exit 0; fi; "
            + _deriveKeyAssign() + "; "
            + "openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass file:\"$d/pass\" -in \"$1\" -base64 2>/dev/null";
    }

    function _writeScript(): string {
        return "set -u; "
            + "umask 077; "
            + "d=$(mktemp -d \"${TMPDIR:-/tmp}/israshell-secrets.XXXXXX\") || exit 2; "
            + "trap 'rm -rf \"$d\"' EXIT; "
            + "head -c \"$2\" > \"$d/in\" || exit 4; "
            + _deriveKeyAssign() + "; "
            + "mkdir -p \"$(dirname \"$1\")\" || exit 5; "
            + "openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass file:\"$d/pass\" -in \"$d/in\" -out \"$d/out\" -base64 || exit 6; "
            + "chmod 600 \"$d/out\" || exit 7; "
            + "mv -f \"$d/out\" \"$1\"";
    }
}
