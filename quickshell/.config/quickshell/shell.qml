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

    // Color palette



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
        onOpenTimeTab: tabIndex => { root.closeOtherPopups("timePopup"); timePopup.openWithTab(tabIndex) }
        onToggleTray: () => { root.closeOtherPopups("trayDrawer"); trayDrawer.toggle() }
        onToggleBattery: () => { root.closeOtherPopups("batteryPopup"); batteryPopup.toggle() }
        onToggleWifi: () => { root.closeOtherPopups("wifiPopup"); wifiPopup.toggle() }
        onToggleBluetooth: () => { root.closeOtherPopups("bluetoothPopup"); bluetoothPopup.toggle() }
        onToggleDashboard: () => { root.closeOtherPopups("dash"); dashboardPopup.toggle() }
        visible: root.barVisible
    }

    ScreenFrame {
        id: screenFrame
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

    // Only one popup open at a time: close all others when one opens.
    function closeOtherPopups(exceptId: string) {
        if (timePopup.isOpen && exceptId !== "timePopup" && typeof timePopup.close === "function") timePopup.close()
        if (trayDrawer.isOpen && exceptId !== "trayDrawer" && typeof trayDrawer.close === "function") trayDrawer.close()
        if (audioPopup.isOpen && exceptId !== "audioPopup" && typeof audioPopup.close === "function") audioPopup.close()
        if (wifiPopup.isOpen && exceptId !== "wifiPopup" && typeof wifiPopup.close === "function") wifiPopup.close()
        if (bluetoothPopup.isOpen && exceptId !== "bluetoothPopup" && typeof bluetoothPopup.close === "function") bluetoothPopup.close()
        if (batteryPopup.isOpen && exceptId !== "batteryPopup" && typeof batteryPopup.close === "function") batteryPopup.close()
        if (projectMenu.isOpen && exceptId !== "projectMenu" && typeof projectMenu.close === "function") projectMenu.close()
        if (clipboardMenu.isOpen && exceptId !== "clipboardMenu" && typeof clipboardMenu.close === "function") clipboardMenu.close()
        if (dashboardPopup.isOpen && exceptId !== "dash" && typeof dashboardPopup.close === "function") dashboardPopup.close()
        if (appLauncher.isOpen && exceptId !== "appLauncher" && typeof appLauncher.close === "function") appLauncher.close()
        if (osdPopup.isOpen && exceptId !== "osdPopup" && typeof osdPopup.close === "function") osdPopup.close()
    }

    // =========================================================
    // IPC HANDLERS
    // =========================================================
    IpcHandler {
        target: "audio"

        function toggle(): void {
            root.closeOtherPopups("audioPopup")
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
            root.closeOtherPopups("projectMenu")
            projectMenu.toggle()
        }

        function open(): void {
            root.closeOtherPopups("projectMenu")
            projectMenu.open()
        }

        function close(): void {
            projectMenu.close()
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.closeOtherPopups("clipboardMenu")
            clipboardMenu.toggle()
        }

        function open(): void {
            root.closeOtherPopups("clipboardMenu")
            clipboardMenu.open()
        }

        function close(): void {
            clipboardMenu.close()
        }
    }

    IpcHandler {
        target: "dashboard"

        function toggle(): void {
            root.closeOtherPopups("dash")
            dashboardPopup.toggle()
        }

        function openTab(index: int): void {
            root.closeOtherPopups("dash")
            dashboardPopup.open(index)
        }

        function toggleTab(index: int): void {
            root.closeOtherPopups("dash")
            dashboardPopup.toggleTab(index)
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.closeOtherPopups("appLauncher")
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
            root.closeOtherPopups("batteryPopup")
            batteryPopup.toggle()
        }
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void {
            root.closeOtherPopups("timePopup")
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
