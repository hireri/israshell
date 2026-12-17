pragma Singleton
import QtQuick
import Quickshell
import qs.style
import qs.components

Singleton {
    id: root

    Component { id: aiAssistantComp; AiAssistantButton {} }
    Component { id: activeWindowComp; ActiveWindow {} }
    Component { id: workspacesComp; Workspaces {} }
    Component { id: mediaComp; MediaPlayer {} }
    Component { id: clockComp; BarClock {} }
    Component { id: screencapComp; ScreencapControls {} }
    Component { id: trayComp; TrayWidget {} }
    Component { id: quicksettingsComp; QuickSettings {} }
    Component { id: dockComp; BarDock {} }
    Component { id: launcherComp; LauncherButton {} }
    Component { id: sysMonitorComp; SysMonitor {} }
    Component { id: systemHealthComp; SystemHealthChip {} }
    Component { id: screenTimeComp; ScreenTimeChip {} }
    Component { id: keyboardComp; KeyboardLayoutChip {} }

    readonly property var definitions: [
        { id: "aiAssistant",   label: Localization.t("widgetService.ai_assistant"),   defaultZone: "left",     component: aiAssistantComp },
        { id: "activeWindow",  label: Localization.t("widgetService.active_window"),  defaultZone: "left",     component: activeWindowComp },
        { id: "sysMonitor",    label: Localization.t("widgetService.system_monitor"), defaultZone: "left",    component: sysMonitorComp },
        { id: "systemHealth",  label: Localization.t("widgetService.system_health"), defaultZone: "disabled", component: systemHealthComp },
        { id: "screenTime",    label: Localization.t("widgetService.screen_time"),   defaultZone: "disabled", component: screenTimeComp },
        { id: "keyboard",      label: Localization.t("widgetService.keyboard_layout"), defaultZone: "right",  component: keyboardComp },
        { id: "media",         label: Localization.t("widgetService.media_player"),   defaultZone: "center",   component: mediaComp },
        { id: "workspaces",    label: Localization.t("widgetService.workspaces"),     defaultZone: "center",   component: workspacesComp },
        { id: "clock",         label: Localization.t("widgetService.clock"),          defaultZone: "center",   component: clockComp },
        { id: "screencap",     label: Localization.t("widgetService.toolbar"),        defaultZone: "right",    component: screencapComp },
        { id: "tray",          label: Localization.t("widgetService.tray"),           defaultZone: "right",    component: trayComp },
        { id: "quicksettings", label: Localization.t("widgetService.quick_settings"), defaultZone: "right",    component: quicksettingsComp },
        { id: "dock",          label: Localization.t("widgetService.dock"),           defaultZone: "disabled", component: dockComp },
        { id: "launcher",      label: Localization.t("widgetService.app_launcher"),   defaultZone: "disabled", component: launcherComp }
    ]

    readonly property var allIds: definitions.map(d => d.id)

    readonly property var componentMap: {
        const m = {};
        for (const d of definitions)
            m[d.id] = d.component;
        return m;
    }

    readonly property var labelMap: {
        const m = {};
        for (const d of definitions)
            m[d.id] = d.label;
        return m;
    }

    function defaultLayout() {
        const layout = { left: [], center: [], right: [], disabled: [] };
        for (const d of definitions)
            layout[d.defaultZone].push(d.id);
        return layout;
    }

    function reconcile(barConfig) {
        const valid = new Set(allIds);
        const left = barConfig.left.filter(id => valid.has(id));
        const center = barConfig.center.items.filter(id => valid.has(id));
        const right = barConfig.right.filter(id => valid.has(id));
        const disabled = barConfig.disabled.filter(id => valid.has(id));

        const known = new Set([...left, ...center, ...right, ...disabled]);
        const missing = allIds.filter(id => !known.has(id));

        const dropped = (barConfig.left.length + barConfig.center.items.length + barConfig.right.length + barConfig.disabled.length) !== (left.length + center.length + right.length + disabled.length);
        if (missing.length === 0 && !dropped)
            return barConfig;

        return Object.assign({}, barConfig, {
            left: left,
            center: Object.assign({}, barConfig.center, { items: center }),
            right: right,
            disabled: [...disabled, ...missing]
        });
    }
}
