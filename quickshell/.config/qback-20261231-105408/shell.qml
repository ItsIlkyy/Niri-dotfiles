import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "components"
import "components/bar"
import "components/dashboard"

ShellRoot {
    id: root

    property string appFont: "FiraCode Nerd Font"
    property bool barVisible: true
    property bool keepScreenOn: false

    // =========================================================
    // SHARED NOTIFICATION SERVER
    // =========================================================
    NotificationServer {
        id: sharedNotifServer
        keepOnReload: true
        bodySupported: true
        actionsSupported: true

        onNotification: notification => {
            notification.tracked = true
        }
    }

    // =========================================================
    // COMPONENTS
    // =========================================================

    BluetoothPopup {
        id: bluetoothPopup
        appFont: root.appFont
    }

    AudioPopup {
        id: audioPopup
        appFont: root.appFont
    }

    ProjectMenu {
        id: projectMenu
        appFont: root.appFont
    }

    ClipboardMenu {
        id: clipboardMenu
        appFont: root.appFont
    }

    Wallpaper {
        id: wallpaperManager
        appFont: root.appFont
    }

    OsdPopup {
        id: osdPopup
        appFont: root.appFont
    }

    BatteryMonitor {
        id: batteryMonitor
        appFont: root.appFont
    }

    // Auto-pause live wallpaper on battery, resume when plugged in (handles "Not charging" at 80% cap)
    Connections {
        target: batteryMonitor
        function onCurrentStatusChanged() {
            if (batteryMonitor.currentStatus === "Discharging") {
                wallpaperManager.setPaused(true)
            } else if (batteryMonitor.isPluggedStatus(batteryMonitor.currentStatus)) {
                wallpaperManager.setPaused(false)
            }
        }
    }

    Lockscreen {
        id: lockscreen
        startLocked: false
        keepScreenOn: root.keepScreenOn
    }

    Bar {
        id: topBar
        appFont: root.appFont
        trayOpen: trayDrawer.isOpen
        batteryOpen: batteryPopup.isOpen
        wifiOpen: wifiPopup.isOpen
        bluetoothOpen: bluetoothPopup.isOpen
        onOpenTimeTab: tabIndex => timePopup.openWithTab(tabIndex)
        onToggleTray: trayDrawer.toggle()
        onToggleBattery: batteryPopup.toggle()
        onToggleWifi: wifiPopup.toggle()
        onToggleBluetooth: bluetoothPopup.toggle()
        onToggleDashboard: dashboardPopup.toggle()
        visible: root.barVisible
    }

    TimePopup {
        id: timePopup
        use24Hour: topBar.use24Hour
    }

    TrayDrawer {
        id: trayDrawer
    }

    BatteryPopup {
        id: batteryPopup
    }

    property var dashboardPopup: Dashboard {
        id: dash
        notifServer: sharedNotifServer
        keepScreenOn: root.keepScreenOn
        onToggleKeepScreenOn: root.keepScreenOn = !root.keepScreenOn
    }

    NotifPopups {
        id: notifPopups
        server: sharedNotifServer
        doNotDisturb: dashboardPopup.doNotDisturb
    }

    Launcher {
        id: appLauncher
    }

    WifiPopup {
        id: wifiPopup
    }

    // =========================================================
    // IPC HANDLERS
    // =========================================================
    IpcHandler {
        target: "audio"

        function toggle(): void {
            audioPopup.toggle()
        }
    }

    IpcHandler {
        target: "awake"

        function toggle(): void {
            root.keepScreenOn = !root.keepScreenOn
        }
    }

    IpcHandler {
        target: "projectMenu"

        function toggle(): void {
            projectMenu.toggle()
        }

        function open(): void {
            projectMenu.open()
        }

        function close(): void {
            projectMenu.close()
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            clipboardMenu.toggle()
        }

        function open(): void {
            clipboardMenu.open()
        }

        function close(): void {
            clipboardMenu.close()
        }
    }

    IpcHandler {
        target: "dashboard"

        function toggle(): void {
            dashboardPopup.toggle()
        }

        function openTab(index: int): void {
            dashboardPopup.open(index)
        }

        function toggleTab(index: int): void {
            dashboardPopup.toggleTab(index)
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            appLauncher.toggle()
        }
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            wallpaperManager.toggle()
        }

        function random(): void {
            wallpaperManager.setRandom()
        }

        function set(path: string): void {
            wallpaperManager.setWallpaper(path)
        }

        function togglePause(): void {
            wallpaperManager.togglePause()
        }

        function pause(): void {
            wallpaperManager.setPaused(true)
        }

        function resume(): void {
            wallpaperManager.setPaused(false)
        }
    }

    IpcHandler {
        target: "battery"

        function toggle(): void {
            batteryPopup.toggle()
        }
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void {
            timePopup.openWithTab(0)
        }
    }

    IpcHandler {
        target: "wifi"

        function toggle(): void {
            wifiPopup.toggle()
        }
    }

    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            bluetoothPopup.toggle()
        }
    }

    IpcHandler {
        target: "bar"

        function toggle(): void {
            root.barVisible = !root.barVisible
        }
    }
}
