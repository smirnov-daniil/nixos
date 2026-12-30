//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import qs.Services
import qs.Modules.Bar
import qs.Modules.Calendar
import qs.Modules.Clipboard
import qs.Modules.ControlCenter
import qs.Modules.Launcher
import qs.Modules.Lock
import qs.Modules.Notifications
import qs.Modules.OSD
import qs.Widgets
import qs.Modules.Session
import qs.Modules.Windows

ShellRoot {
    id: root

    Bar {
        calendar: calendar
        controlCenter: controlCenter
        notificationHistory: notifications.item
        sessionMenu: session
    }

    Osd { id: osd }
    Sound { onChanged: (icon, level) => osd.show(icon, level) }
    Brightness { onChanged: (icon, level) => osd.show(icon, level) }
    BatteryAlerts {}

    Shortcuts {
        id: shortcuts
    }

    IpcHandler {
        target: "shortcuts"

        function toggle(entries: string): void {
            shortcuts.entries = JSON.parse(entries).menu;
            shortcuts.toggle();
        }
    }

    Launcher {
        id: launcher
        actions: [
            ["Windows", "view-grid", () => windowSwitcher.toggle()],
            ["Clipboard", "edit-paste", () => clipboard.toggle()],
            ["Calendar", "x-office-calendar", () => calendar.toggle()],
            ["Network", "network-wireless", () => controlCenter.openTab("network")],
            ["Bluetooth", "bluetooth", () => controlCenter.openTab("bluetooth")],
            ["Audio", "audio-volume-high", () => controlCenter.openTab("audio")],
            ["System", "preferences-system", () => controlCenter.openTab("system")],
            ["Session", "system-shutdown", () => session.toggle()],
            [SystemActions.idleInhibited ? "Resume idle lock" : "Keep awake for 30 minutes",
                "preferences-desktop-screensaver", () => SystemActions.toggleAwakeTimer()]
        ].concat(notifications.item ? [
            ["Notifications", "dialog-information", () => notifications.item.toggle()],
            ["Toggle Do Not Disturb", "dialog-information", () => Notifs.toggleDnd()]
        ] : [])
    }

    Clipboard {
        id: clipboard
    }

    WindowSwitcher {
        id: windowSwitcher
    }

    ControlCenter {
        id: controlCenter
    }

    LazyLoader {
        id: notifications
        active: Quickshell.env("QS_NOTIFICATIONS") !== "false"

        Scope {
            function toggle(): void {
                history.toggle();
            }

            Popups {}
            History {
                id: history
            }

            IpcHandler {
                target: "history"

                function toggle(): void {
                    history.toggle();
                }
            }
        }
    }

    Calendar {
        id: calendar
    }

    LockScreen {
        id: lockScreen
    }

    SessionMenu {
        id: session
        lockScreen: lockScreen
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            launcher.toggle();
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            clipboard.toggle();
        }
    }

    IpcHandler {
        target: "windows"

        function toggle(): void {
            windowSwitcher.toggle();
        }
    }

    IpcHandler {
        target: "controlcenter"

        function status(): string {
            return JSON.stringify({
                tab: !controlCenter.shown ? null : controlCenter.routing ? "browsec" : controlCenter.tab,
                idleInhibited: SystemActions.idleInhibited,
                awakeUntil: SystemActions.timedAwake ? SystemActions.awakeUntil : null,
                nightLight: SystemActions.nightLight,
                nightTemperature: SystemActions.nightTemperature,
                dnd: notifications.item ? Notifs.dnd : null,
                scheduledDnd: notifications.item ? Notifs.scheduledDnd : null,
                effectiveDnd: notifications.item ? Notifs.effectiveDnd : null
            });
        }

        function setAwake(enabled: bool, minutes: int): bool {
            if (minutes < 0 || minutes > 1440 || (!enabled && minutes !== 0))
                return false;
            SystemActions.setAwake(enabled, minutes);
            return true;
        }

        function setNightLight(enabled: bool): void {
            SystemActions.nightLight = enabled;
        }

        function setNightTemperature(kelvin: int): bool {
            if (kelvin < 2500 || kelvin > 6500)
                return false;
            SystemActions.setNightTemperature(kelvin);
            return true;
        }

        function setDnd(enabled: bool): bool {
            if (!notifications.item)
                return false;
            if (Notifs.dnd !== enabled)
                Notifs.toggleDnd();
            return true;
        }

        function setScheduledDnd(enabled: bool): bool {
            if (!notifications.item)
                return false;
            if (Notifs.scheduledDnd !== enabled)
                Notifs.toggleScheduledDnd();
            return true;
        }

        function close(): void {
            controlCenter.shown = false;
        }

        function toggle(): void {
            controlCenter.toggle();
        }

        function openTab(name: string): void {
            controlCenter.openTab(name);
        }
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void {
            calendar.toggle();
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): void {
            session.toggle();
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): void {
            lockScreen.lock();
        }

        function secure(): bool {
            return lockScreen.secure;
        }
    }
}
