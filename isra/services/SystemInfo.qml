pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.style

Singleton {
    id: root

    property string distroName: "Linux"
    property string distroId: "linux"
    property string logo: "distributor-logo-linux"
    property string uptime: "unknown"
    property string kernel: "unknown"
    property string username: "unknown"
    property string hostname: "unknown"

    readonly property string compositor: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland"
        : Quickshell.env("NIRI_SOCKET") ? "niri"
        : "unknown"

    readonly property string session: {
        const type = Quickshell.env("WAYLAND_DISPLAY") ? "Wayland" : Quickshell.env("DISPLAY") ? "X11" : "unknown";
        const titled = compositor.charAt(0).toUpperCase() + compositor.slice(1);
        return compositor !== "unknown" ? titled + " + " + type : type;
    }

    property string cpu: "Unknown CPU"
    property string gpu: "Unknown GPU"
    property string memory: "Unknown RAM"
    property string motherboard: "Unknown"
    property string shellName: "Unknown SHELL"
    property string shellVersion: "Unknown SHELLVER"
    property string quickshellVersion: "Unknown"

    property int packageCount: 0
    property string packageManager: "unknown"
    property int flatpakCount: 0

    readonly property string packages: root.packageCount > 0
        ? root.packageCount + " (" + root.packageManager + ")"
          + (root.flatpakCount > 0 ? ", " + root.flatpakCount + " (flatpak)" : "")
        : "unknown"

    readonly property int historyLength: 40
    readonly property int pollInterval: 2000

    signal cycleStarted()

    property real cpuUsage: 0
    property real ramUsage: 0
    property real swapUsage: 0
    property real gpuUsage: -1
    property real cpuTemp: -1
    property real gpuTemp: -1

    property string ramUsedLabel: "—"
    property string ramTotalLabel: "—"
    property string swapUsedLabel: "—"
    property string swapTotalLabel: "—"

    property string gpuPower: "—"
    property string cpuPower: "—"
    property string cpuFreq: "—"
    property string gpuFreq: "—"

    property var cpuHistory: []
    property var ramHistory: []
    property var swapHistory: []
    property var gpuHistory: []
    property var cpuTempHistory: []
    property var gpuTempHistory: []

    function celsiusToFahrenheit(c) {
        return c * 9 / 5 + 32;
    }

    readonly property real cpuTempDisplay: cpuTemp < 0 ? -1 : (Config.useFahrenheit ? celsiusToFahrenheit(cpuTemp) : cpuTemp)
    readonly property real gpuTempDisplay: gpuTemp < 0 ? -1 : (Config.useFahrenheit ? celsiusToFahrenheit(gpuTemp) : gpuTemp)
    readonly property string tempUnit: Config.useFahrenheit ? "°F" : "°C"

    readonly property var cpuTempHistoryDisplay: Config.useFahrenheit ? cpuTempHistory.map(c => celsiusToFahrenheit(c)) : cpuTempHistory

    readonly property var metrics: [
        { id: "cpu",  label: Localization.t("sysMonitor.cpu"),  icon: "memory",          color: Colors.md3.primary },
        { id: "ram",  label: Localization.t("sysMonitor.ram"),  icon: "memory-alt",      color: Colors.md3.tertiary },
        { id: "gpu",  label: Localization.t("sysMonitor.gpu"),  icon: "videogame-asset", color: Colors.md3.secondary },
        { id: "temp", label: Localization.t("sysMonitor.temp"), icon: "thermostat",      color: Colors.md3.error },
        { id: "swap", label: Localization.t("sysMonitor.swap"), icon: "swap-horiz",      color: Colors.md3.outline }
    ]

    function metricValue(id) {
        switch (id) {
        case "cpu":  return root.cpuUsage;
        case "ram":  return root.ramUsage;
        case "gpu":  return Math.max(0, root.gpuUsage);
        case "temp":
            return Math.max(root.cpuTempDisplay, root.gpuTempDisplay);
        case "swap": return root.swapUsage;
        }
        return 0;
    }

    function metricAvailable(id) {
        switch (id) {
        case "gpu":  return root.gpuUsage >= 0;
        case "temp": return root.cpuTemp >= 0 || root.gpuTemp >= 0;
        default:     return true;
        }
    }

    function metricDetail(id) {
        switch (id) {
        case "cpu":  
            let cpuName = root.cpu.replace(/ \d+-Core| Processor| CPU/gi, "").trim();
            let cpuSpecs = [];
            if (root.cpuFreq !== "—" && root.cpuFreq !== "") cpuSpecs.push(root.cpuFreq);
            if (root.cpuPower !== "—" && root.cpuPower !== "") cpuSpecs.push(root.cpuPower);
            return cpuName + (cpuSpecs.length > 0 ? "\n" + cpuSpecs.join(" • ") : "");

        case "ram":  
            return root.ramUsedLabel + " / " + root.ramTotalLabel;

        case "gpu":  
            let gpuName = root.gpu.replace(/AMD |NVIDIA |Intel /gi, "").trim();
            let gpuSpecs = [];
            if (root.gpuFreq !== "—" && root.gpuFreq !== "") gpuSpecs.push(root.gpuFreq);
            if (root.gpuPower !== "—" && root.gpuPower !== "") gpuSpecs.push(root.gpuPower);
            return gpuName + (gpuSpecs.length > 0 ? "\n" + gpuSpecs.join(" • ") : "");

        case "temp": 
            let tempParts = [];
            if (root.cpuTemp >= 0) {
                tempParts.push("CPU " + Math.round(root.cpuTempDisplay) + root.tempUnit + (root.cpuPower !== "—" ? " • " + root.cpuPower : ""));
            }
            if (root.gpuTemp >= 0) {
                tempParts.push("GPU " + Math.round(root.gpuTempDisplay) + root.tempUnit + (root.gpuPower !== "—" ? " • " + root.gpuPower : ""));
            }
            return tempParts.length > 0 ? tempParts.join("\n") : "—";

        case "swap":  
            return root.swapUsedLabel + " / " + root.swapTotalLabel;
        }
        return "";
    }

    function metricHistory(id) {
        switch (id) {
        case "cpu":  return root.cpuHistory;
        case "ram":  return root.ramHistory;
        case "gpu":  return root.gpuHistory;
        case "temp": return root.cpuTempHistoryDisplay;
        case "swap": return root.swapHistory;
        }
        return [];
    }

    function metricScale(id) {
        if (id === "temp") {
            return Config.useFahrenheit ? 250 : 120;
        }
        return 100;
    }

    property real _stageCpuUsage: 0
    property real _stageRamUsage: 0
    property real _stageSwapUsage: 0
    property real _stageCpuTemp: -1
    property real _stageGpuUsage: -1
    property real _stageGpuTemp: -1
    property string _stageRamUsedLabel: "—"
    property string _stageRamTotalLabel: "—"
    property string _stageSwapUsedLabel: "—"
    property string _stageSwapTotalLabel: "—"

    property string _stageGpuPower: "—"
    property string _stageCpuPower: "—"
    property string _stageCpuFreq: "—"
    property string _stageGpuFreq: "—"

    property bool _isFirstRun: true

    function _pushHistory(arrName, value) {
        const arr = root[arrName].slice();
        arr.push(value);
        while (arr.length > root.historyLength)
            arr.shift();
        root[arrName] = arr;
    }

    function _commitMetrics() {
        root.cpuUsage = root._stageCpuUsage;
        root.ramUsage = root._stageRamUsage;
        root.swapUsage = root._stageSwapUsage;
        root.ramUsedLabel = root._stageRamUsedLabel;
        root.ramTotalLabel = root._stageRamTotalLabel;
        root.swapUsedLabel = root._stageSwapUsedLabel;
        root.swapTotalLabel = root._stageSwapTotalLabel;

        root.gpuPower = root._stageGpuPower;
        root.cpuPower = root._stageCpuPower;
        root.cpuFreq = root._stageCpuFreq;
        root.gpuFreq = root._stageGpuFreq;
        
        if (root._stageCpuTemp !== -1) root.cpuTemp = root._stageCpuTemp;
        if (root._stageGpuUsage !== -1) root.gpuUsage = root._stageGpuUsage;
        if (root._stageGpuTemp !== -1) root.gpuTemp = root._stageGpuTemp;

        root._pushHistory("cpuHistory", root.cpuUsage);
        root._pushHistory("ramHistory", root.ramUsage);
        root._pushHistory("swapHistory", root.swapUsage);
        if (root.cpuTemp >= 0) root._pushHistory("cpuTempHistory", root.cpuTemp);
        if (root.gpuUsage >= 0) root._pushHistory("gpuHistory", root.gpuUsage);
        if (root.gpuTemp >= 0) root._pushHistory("gpuTempHistory", root.gpuTemp);
    }

    property var _prevCpuTotal: 0
    property var _prevCpuIdle: 0

    function _readCpuUsage(statLine) {
        const parts = statLine.trim().split(/\s+/).slice(1).map(Number);
        const idle = parts[3] + (parts[4] || 0);
        const total = parts.reduce((a, b) => a + b, 0);

        const prevTotal = root._prevCpuTotal;
        const prevIdle = root._prevCpuIdle;

        const totalDelta = total - prevTotal;
        const idleDelta = idle - prevIdle;

        root._prevCpuTotal = total;
        root._prevCpuIdle = idle;

        if (prevTotal === 0 || totalDelta <= 0)
            return null;

        return Math.max(0, Math.min(100, 100 * (1 - idleDelta / totalDelta)));
    }

    function _formatKb(kb) {
        const mb = kb / 1024;
        if (mb < 1024)
            return Math.round(mb) + " MB";
        return (mb / 1024).toFixed(1) + " GB";
    }

    property int _liveConsumers: 0
    readonly property bool _liveMetricsActive: root._liveConsumers > 0
    function registerLiveConsumer() { root._liveConsumers++; }
    function unregisterLiveConsumer() { root._liveConsumers = Math.max(0, root._liveConsumers - 1); }

    Timer {
        id: usageTimer
        interval: root.pollInterval
        running: root._liveMetricsActive
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!root._isFirstRun) {
                root._commitMetrics();
                root.cycleStarted();
            }

            fileProcStat.reload();
            fileMemInfo.reload();
            tempProc.running = true;
            gpuProc.running = true;
            cpuFreqProc.running = true;
        }
    }

    Process {
        id: cpuFreqProc
        command: ["sh", "-c", "awk '/cpu MHz/ {sum+=$4; count++} END {if (count>0) printf \"%.1f GHz\", sum/count/1000; else print \"—\"}' /proc/cpuinfo"]
        stdout: SplitParser {
            onRead: data => root._stageCpuFreq = data.trim()
        }
    }

    FileView {
        id: fileProcStat
        path: "/proc/stat"
        onTextChanged: {
            const text = fileProcStat.text();
            if (!text) return;
            const firstLine = text.split("\n")[0];
            const usage = root._readCpuUsage(firstLine);
            if (usage !== null) {
                root._stageCpuUsage = usage;
            }
        }
    }

    FileView {
        id: fileMemInfo
        path: "/proc/meminfo"
        onTextChanged: {
            const text = fileMemInfo.text();
            if (!text) return;

            const vals = {};
            text.split("\n").forEach(line => {
                const m = line.match(/^(\w+):\s+(\d+)/);
                if (m) vals[m[1]] = parseInt(m[2], 10);
            });

            const memTotal = vals["MemTotal"] || 0;
            const memAvail = vals["MemAvailable"] !== undefined ? vals["MemAvailable"] : vals["MemFree"] || 0;
            const memUsed = Math.max(0, memTotal - memAvail);

            const swapTotal = vals["SwapTotal"] || 0;
            const swapFree = vals["SwapFree"] || 0;
            const swapUsed = Math.max(0, swapTotal - swapFree);

            if (memTotal > 0) {
                root._stageRamUsage = Math.max(0, Math.min(100, 100 * memUsed / memTotal));
                root._stageRamUsedLabel = root._formatKb(memUsed);
                root._stageRamTotalLabel = root._formatKb(memTotal);
            }

            if (swapTotal > 0) {
                root._stageSwapUsage = Math.max(0, Math.min(100, 100 * swapUsed / swapTotal));
                root._stageSwapUsedLabel = root._formatKb(swapUsed);
                root._stageSwapTotalLabel = root._formatKb(swapTotal);
            } else {
                root._stageSwapUsage = 0;
                root._stageSwapUsedLabel = "0 B";
                root._stageSwapTotalLabel = "0 B";
            }
        }
    }

    Process {
        id: tempProc
        command: ["sh", "-c", "for hw in /sys/class/hwmon/hwmon*; do n=$(cat \"$hw/name\" 2>/dev/null); if [ \"$n\" = k10temp ] || [ \"$n\" = coretemp ]; then for l in \"$hw\"/temp*_label; do [ -f \"$l\" ] || continue; lbl=$(cat \"$l\"); case \"$lbl\" in Tctl|Tdie|Package*|Tccd1) b=${l%_label}; cat \"${b}_input\"; exit 0;; esac; done; [ -f \"$hw/temp1_input\" ] && cat \"$hw/temp1_input\" && exit 0; fi; done; for hw in /sys/class/hwmon/hwmon*; do n=$(cat \"$hw/name\" 2>/dev/null); [ \"$n\" = acpitz ] && continue; [ -f \"$hw/temp1_input\" ] && cat \"$hw/temp1_input\" && exit 0; done; cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null"]
        stdout: SplitParser {
            onRead: data => {
                const val = parseFloat(data.trim());
                if (!isNaN(val)) root._stageCpuTemp = val > 1000 ? val / 1000 : val;
            }
        }
    }

    Process {
        id: gpuProc
        command: ["nvtop", "-s"]
        property var _chunks: []
        stdout: SplitParser {
            onRead: data => gpuProc._chunks.push(data)
        }
        onRunningChanged: {
            if (running) {
                gpuProc._chunks = [];
                return;
            }
            try {
                let raw = gpuProc._chunks.join("").trim();
                if (raw && raw !== "") {
                    let parsed;
                    try {
                        parsed = JSON.parse(raw);
                    } catch (_) {
                        parsed = JSON.parse(raw.replace(/"\s+"([^"]+)":/g, '", "$1":'));
                    }

                    const isV1 = !Array.isArray(parsed) && parsed && Array.isArray(parsed.devices);
                    const devices = Array.isArray(parsed) ? parsed : (isV1 ? parsed.devices : []);

                    if (devices.length > 0) {
                        let cpuDev = null;
                        let gpuDev = null;

                        for (let i = 0; i < devices.length; i++) {
                            let dev = devices[i];
                            if (typeof dev.integrated_graphics === "boolean") {
                                if (dev.integrated_graphics) {
                                    cpuDev = dev;
                                } else {
                                    gpuDev = dev;
                                }
                            } else {
                                let name = dev.device_name || "";
                                let lowName = name.toLowerCase();
                                if (lowName.includes("processor") || lowName.includes("cpu") || lowName.includes("ryzen") || lowName.includes("intel")) {
                                    cpuDev = dev;
                                } else {
                                    gpuDev = dev;
                                }
                            }
                        }

                        if (!gpuDev) {
                            gpuDev = devices[0];
                        }

                        const parseTemp = val => {
                            if (val === null || val === undefined) return NaN;
                            if (typeof val === "number") return isV1 ? (val - 273150) / 1000 : val;
                            return parseInt(val, 10);
                        };
                        const parsePower = val => {
                            if (val === null || val === undefined) return "—";
                            if (typeof val === "number") return Math.round(val / 1000) + "W";
                            const s = String(val).trim();
                            return s || "—";
                        };
                        const parseClock = val => {
                            if (val === null || val === undefined) return "—";
                            if (typeof val === "number") {
                                const mhz = isV1 ? Math.round(val / 1e6) : Math.round(val);
                                return isNaN(mhz) ? "—" : mhz + " MHz";
                            }
                            const n = parseInt(val, 10);
                            return isNaN(n) ? "—" : n + " MHz";
                        };

                        if (gpuDev) {
                            let usage = typeof gpuDev.gpu_util === "number" ? gpuDev.gpu_util : parseInt(gpuDev.gpu_util, 10);
                            let temp = parseTemp(gpuDev.temp);
                            let name = gpuDev.device_name;

                            if (name) {
                                if (root.gpu === "Unknown GPU" || root.gpu === "") root.gpu = name;
                            }

                            if (!isNaN(usage)) root._stageGpuUsage = Math.max(0, Math.min(100, usage));
                            if (!isNaN(temp)) root._stageGpuTemp = temp;
                            root._stageGpuPower = parsePower(gpuDev.power_draw);
                            root._stageGpuFreq = parseClock(gpuDev.gpu_clock);
                        }

                        if (cpuDev) {
                            root._stageCpuPower = parsePower(cpuDev.power_draw);
                            let cpuTempFromNvtop = parseTemp(cpuDev.temp);
                            if (!isNaN(cpuTempFromNvtop) && root._stageCpuTemp === -1) {
                                root._stageCpuTemp = cpuTempFromNvtop;
                            }
                        }
                    }
                }
            } catch (e) {
                console.warn("nvtop JSON Parsing Exception: ", e);
            }

            if (root._isFirstRun) {
                root._isFirstRun = false;
                root._commitMetrics();
            }
        }
    }

    function formatUptime(seconds) {
        let s = Math.floor(seconds);
        let d = Math.floor(s / 86400);
        s %= 86400;
        let h = Math.floor(s / 3600);
        s %= 3600;
        let m = Math.floor(s / 60);
        let parts = [];
        if (d > 0) parts.push(d + "d");
        if (h > 0) parts.push(h + "h");
        if (m > 0 || parts.length === 0) parts.push(m + "m");
        return parts.join(" ");
    }

    Component.onCompleted: {
        identityProc.running = true;
        kernelProc.running = true;
        hardwareProc.running = true;
        shellProc.running = true;
        quickshellProc.running = true;
        if (root._fetchCardPresent)
            packagesProc.running = true;
        fileOsRelease.reload();
        fileUptime.reload();
    }

    Timer {
        id: uptimeTimer
        interval: 30000
        running: true
        repeat: true
        onTriggered: fileUptime.reload()
    }

    property bool _fetchCardPresent: false
    on_FetchCardPresentChanged: if (_fetchCardPresent) packagesProc.running = true

    Timer {
        id: packagesTimer
        interval: 600000
        running: root._fetchCardPresent
        repeat: true
        onTriggered: packagesProc.running = true
    }

    Process {
        id: kernelProc
        command: ["uname", "-r"]
        stdout: SplitParser {
            onRead: data => root.kernel = data.trim()
        }
    }

    Process {
        id: hardwareProc
        command: ["sh", "-c", "cpu=$(grep -m1 'model name' /proc/cpuinfo | sed 's/.*: //; s/ Processor//g; s/ CPU//g; s/ @ .*//; s/(R)//g; s/(TM)//g; s/  */ /g; s/^ *//; s/ *$//'); " + "gpu=$(/usr/bin/lspci -nn 2>/dev/null | grep -iE 'vga|3d|display' | sed 's/ \\[[0-9a-f:]\\+\\]//g; s/.*: //' | sed 's/.*\\[\\([^]]*\\)\\].*/\\1/' | grep -iE 'Radeon|GeForce|RTX|GTX|Iris|UHD|Arc|Quadro|Tesla|Mali|Adreno' | sed 's/ \\/ .*//' | head -1); " + "if [ -z \"$gpu\" ]; then " + "  gpu=$(/usr/bin/lspci -nn 2>/dev/null | grep -iE 'vga|3d|display' | sed 's/ \\[[0-9a-f:]\\+\\]//g; s/.*: //; s/.*\\[\\([^]]*\\)\\].*/\\1/; s/ Corporation//g; s/ Inc\\.//g; s/ (rev.*)//g' | head -1); " + "fi; " + "[ -z \"$gpu\" ] && gpu='Unknown GPU'; " + "mem=$(/usr/bin/free -h 2>/dev/null | awk '/^Mem:/ {print $2}'); " + "board='Unknown'; " + "if [ -r /sys/class/dmi/id/board_name ]; then " + "  board=$(cat /sys/class/dmi/id/board_name 2>/dev/null | sed 's/ Corporation//g; s/ Inc\\.//g; s/ Ltd\\.//g; s/ Co\\.//g; s/  */ /g; s/^ *//; s/ *$//'); " + "fi; " + "if [ \"$board\" = 'Unknown' ] || [ -z \"$board\" ]; then " + "  if command -v dmidecode >/dev/null 2>&1 && [ -r /dev/mem ] || [ -r /sys/firmware/dmi/tables/DMI ]; then " + "    board=$(dmidecode -s baseboard-product-name 2>/dev/null | sed 's/ Corporation//g; s/ Inc\\.//g; s/ Ltd\\.//g; s/ Co\\.//g; s/  */ /g; s/^ *//; s/ *$//' | head -1); " + "  fi; " + "fi; " + "[ -z \"$board\" ] && board='Unknown'; " + "echo \"${cpu:-Unknown}|${gpu}|${mem:-Unknown}|${board}\""]
        stdout: SplitParser {
            onRead: data => {
                let parts = data.trim().split('|');
                if (parts[0] && parts[0] !== "Unknown") root.cpu = parts[0];
                if (parts[1] && parts[1] !== "Unknown GPU" && parts[1] !== "" && root.gpu === "Unknown GPU") root.gpu = parts[1];
                if (parts[2] && parts[2] !== "Unknown") {
                    let match = parts[2].match(/^([\d.]+)([A-Za-z]+)$/);
                    if (match) {
                        let value = parseFloat(match[1]);
                        let unit = match[2].toUpperCase();
                        if (unit.startsWith("G")) value = value * 1.073741824;
                        else if (unit.startsWith("M")) value = value * 1.048576;
                        root.memory = Math.round(value) + "GB RAM";
                    } else {
                        root.memory = parts[2].toUpperCase().replace("I", "i") + "B RAM";
                    }
                }
                if (parts[3] && parts[3] !== "Unknown" && parts[3] !== "") root.motherboard = parts[3];
            }
        }
    }

    Process {
        id: shellProc
        command: ["sh", "-c", "echo \"$(basename $SHELL)|$($SHELL --version 2>/dev/null | grep -oE '[0-9]+\\.[0-9]+\\.[0-9]+' | head -1)\""]
        stdout: SplitParser {
            onRead: data => {
                let parts = data.trim().split('|');
                if (parts[0]) {
                    let sName = parts[0];
                    root.shellName = sName.charAt(0).toUpperCase() + sName.slice(1) + " shell";
                }
                if (parts[1]) root.shellVersion = parts[1];
            }
        }
    }

    Process {
        id: quickshellProc
        command: ["qs", "--version"]
        stdout: SplitParser {
            onRead: data => {
                const match = data.trim().match(/^(Quickshell\s+[\d.]+)/);
                if (match) root.quickshellVersion = match[1];
            }
        }
    }

    Process {
        id: packagesProc
        command: ["sh", "-c", "export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; " + "n=''; mgr=''; " + "if command -v pacman >/dev/null 2>&1; then n=$(pacman -Qq 2>/dev/null | wc -l); mgr=pacman; " + "elif command -v dpkg-query >/dev/null 2>&1; then n=$(dpkg-query -f '.\\n' -W 2>/dev/null | wc -l); mgr=dpkg; " + "elif command -v rpm >/dev/null 2>&1; then n=$(rpm -qa 2>/dev/null | wc -l); mgr=rpm; " + "elif command -v xbps-query >/dev/null 2>&1; then n=$(xbps-query -l 2>/dev/null | wc -l); mgr=xbps; " + "elif command -v apk >/dev/null 2>&1; then n=$(apk info 2>/dev/null | wc -l); mgr=apk; " + "fi; " + "f=0; if command -v flatpak >/dev/null 2>&1; then f=$(flatpak list --app 2>/dev/null | wc -l); fi; " + "echo \"${n:-0}|${mgr:-unknown}|${f:-0}\""]
        stdout: SplitParser {
            onRead: data => {
                const parts = data.trim().split('|');
                root.packageCount = parseInt(parts[0]) || 0;
                root.packageManager = parts[1] || "unknown";
                root.flatpakCount = parseInt(parts[2]) || 0;
            }
        }
    }

    Process {
        id: identityProc
        command: ["sh", "-c", "echo \"$(whoami)|$(hostname)\""]
        stdout: SplitParser {
            onRead: data => {
                let parts = data.trim().split('|');
                if (parts[0]) root.username = parts[0];
                if (parts[1]) root.hostname = parts[1];
            }
        }
    }

    function _parseOsRelease() {
        const text = fileOsRelease.text();
        if (!text) return;

        const prettyMatch = text.match(/^PRETTY_NAME="(.+?)"/m);
        const nameMatch = text.match(/^NAME="(.+?)"/m);
        root.distroName = prettyMatch ? prettyMatch[1] : nameMatch ? nameMatch[1] : "Linux";

        const idMatch = text.match(/^ID="?(.+?)"?$/m);
        root.distroId = idMatch ? idMatch[1].toLowerCase() : "unknown";

        const logoMatch = text.match(/^LOGO="?(.+?)"?$/m);
        if (logoMatch && logoMatch[1].trim().length > 0) {
            root.logo = logoMatch[1].trim();
        } else {
            root.logo = "distributor-logo-" + root.distroId;
        }
    }

    FileView {
        id: fileOsRelease
        path: "/etc/os-release"

        blockLoading: true

        Component.onCompleted: root._parseOsRelease()
        onTextChanged: root._parseOsRelease()
    }

    FileView {
        id: fileUptime
        path: "/proc/uptime"
        onTextChanged: {
            const content = fileUptime.text();
            if (!content) return;
            const rawSecs = content.split(" ")[0];
            root.uptime = formatUptime(parseFloat(rawSecs));
        }
    }
}