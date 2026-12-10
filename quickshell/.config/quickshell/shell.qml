import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "components"
import "components/bar"
import "components/dashboard"
import "components/wifi"

ShellRoot {
    id: root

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
    Wallpaper {
        id: wallpaperManager
    }

    OsdPopup {
        id: osdPopup
    }

    Lockscreen {
        id: lockscreen
        startLocked: true
    }

    Bar {
        id: topBar
        trayOpen: trayDrawer.isOpen
        batteryOpen: batteryPopup.isOpen
        wifiOpen: wifiPopup.isOpen
        onOpenTimeTab: tabIndex => timePopup.openWithTab(tabIndex)
        onToggleTray: trayDrawer.toggle()
        onToggleBattery: batteryPopup.toggle()
        onToggleWifi: wifiPopup.toggle()
        onToggleDashboard: dashboardPopup.toggle()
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
}
