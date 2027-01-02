import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

Scope {
    id: batteryMonitor

    property string appFont: "FiraCode Nerd Font"

    // Color palette
    property color frameColor: "#2e3440"
    property color accentColor: "#d2a8ff"
    property color shadowColor: "#00000066"
    readonly property string batPath: "/sys/class/power_supply/BAT0"
    readonly property string capPath: batPath + "/capacity"
    readonly property string statusPath: batPath + "/status"
    readonly property int minBat: 40
    readonly property int maxBat: 80

    property int currentCapacity: -1
    property string currentStatus: ""
    property string lastNotifiedBat: ""
    property string lastStatus: ""

    // Banner UI state
    property bool isOpen: false
    property string bannerIcon: "󰂄"
    property string bannerAccent: "#a3be8c"
    property string bannerTitle: ""
    property string bannerBody: ""
    property int bannerPercent: 0

    function isPluggedStatus(st) {
        return st === "Charging" || st === "Not charging" || st === "Full"
    }

    function showBanner(icon, accent, title, body, pct, durationMs) {
        bannerIcon = icon
        bannerAccent = accent
        bannerTitle = title
        bannerBody = body
        bannerPercent = pct

        hideTimer.interval = durationMs || 10000
        hideTimer.restart()

        if (!isOpen) {
            closeAnim.stop()
            isOpen = true
            openAnim.restart()
        }
    }

    function evaluateBattery(rawCap, rawStatus) {
        let capStr = String(rawCap || "").trim()
        let status = String(rawStatus || "").trim()
        let curBat = parseInt(capStr, 10)

        if (capStr.length === 0 || isNaN(curBat) || status.length === 0) {
            return
        }

        currentCapacity = curBat
        currentStatus = status

        if (lastStatus.length === 0) {
            lastStatus = status
            if (isPluggedStatus(status) && curBat >= maxBat) {
                lastNotifiedBat = String(Math.floor(curBat / 5) * 5)
            }
        } else if (status !== lastStatus) {
            let wasPlugged = isPluggedStatus(lastStatus)
            let nowPlugged = isPluggedStatus(status)

            if (nowPlugged && !wasPlugged) {
                if (curBat >= maxBat) {
                    showBanner(
                        "󰂄",
                        "#88c0d0",
                        "Charger Plugged In (" + curBat + "%)",
                        "Held at " + maxBat + "% charge cap.",
                        curBat,
                        4000
                    )
                    lastNotifiedBat = String(Math.floor(curBat / 5) * 5)
                } else {
                    showBanner(
                        "󰂄",
                        "#a3be8c",
                        "Charger Plugged In",
                        "Power connected at " + curBat + "%",
                        curBat,
                        3000
                    )
                    lastNotifiedBat = ""
                }
            } else if (status === "Discharging" && wasPlugged) {
                showBanner(
                    "󱟞",
                    "#ebcb8b",
                    "Charger Unplugged",
                    "Running on battery at " + curBat + "%",
                    curBat,
                    3000
                )
                lastNotifiedBat = ""
            }

            lastStatus = status
        }

        if (status === "Discharging" && curBat <= minBat) {
            let threshold = Math.floor((curBat - 1) / 5) * 5
            let thresholdStr = String(threshold)
            if (lastNotifiedBat !== thresholdStr) {
                showBanner(
                    "󰂃",
                    "#bf616a",
                    "Low Battery (" + curBat + "%)",
                    "Please plug in the charger.",
                    curBat,
                    10000
                )
                lastNotifiedBat = thresholdStr
            }
        } else if (isPluggedStatus(status) && curBat >= maxBat) {
            let threshold = Math.floor(curBat / 5) * 5
            let thresholdStr = String(threshold)
            if (lastNotifiedBat !== thresholdStr) {
                showBanner(
                    "󰁹",
                    "#88c0d0",
                    "Charge Limit Reached (" + curBat + "%)",
                    "Battery reached " + maxBat + "% cap.",
                    curBat,
                    4000
                )
                lastNotifiedBat = thresholdStr
            }
        }
    }

    function readNow() {
        batReadProc.running = false
        batReadProc.running = true
    }

    // =========================================================
    // PRIMARY: Instant sysfs FileView watchers
    // =========================================================
    FileView {
        id: capFile
        path: batteryMonitor.capPath
        watchChanges: true
        blockWrites: true

        onLoaded: batteryMonitor.evaluateBattery(text(), statusFile.text())
        onFileChanged: capFile.reload()
    }

    FileView {
        id: statusFile
        path: batteryMonitor.statusPath
        watchChanges: true
        blockWrites: true

        onLoaded: batteryMonitor.evaluateBattery(capFile.text(), text())
        onFileChanged: statusFile.reload()
    }

    // =========================================================
    // INSTANT AC / BATTERY D-BUS WATCHER (catches plug/unplug immediately)
    // =========================================================
    Process {
        id: upowerWatch
        running: true
        command: ["sh", "-c", "upower --monitor 2>/dev/null || true"]

        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("battery_") !== -1 || line.indexOf("line_power_") !== -1) {
                    batteryMonitor.readNow()
                }
            }
        }
    }

    Process {
        id: batReadProc
        running: true
        command: [
            "sh", "-c",
            "printf '%s|%s' \"$(cat '" + batteryMonitor.capPath + "' 2>/dev/null || true)\" \"$(cat '" + batteryMonitor.statusPath + "' 2>/dev/null || true)\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.split("|")
                batteryMonitor.evaluateBattery(parts[0] || "", parts.slice(1).join("|"))
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 3000
        repeat: false
        onTriggered: {
            openAnim.stop()
            closeAnim.restart()
        }
    }

    // =========================================================
    // CENTERED OSD-STYLE BATTERY POPUP
    // =========================================================
    PanelWindow {
        id: batWin
        visible: batteryMonitor.isOpen || closeAnim.running
        color: "transparent"

        anchors {
            bottom: true
        }
        margins {
            bottom: 84
        }

        implicitWidth: 380
        implicitHeight: 118

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        Rectangle {
            id: card
            anchors.fill: parent
            anchors.leftMargin: 30
            anchors.rightMargin: 30
            anchors.topMargin: 22
            anchors.bottomMargin: 34
            radius: 15
            color: "#f2242933"
            border.width: 1.5
            border.color: batteryMonitor.bannerAccent

            opacity: 0.0
            scale: 0.94

            CardShadow { radius: 15; blur: 22; offsetY: 7; color: "#b3000000"; bleedTop: 22; bleedLeft: 30; bleedRight: 30; bleedBottom: 34 }

            ParallelAnimation {
                id: openAnim
                NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { target: card; property: "scale"; from: 0.94; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
            }

            ParallelAnimation {
                id: closeAnim
                NumberAnimation { target: card; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
                NumberAnimation { target: card; property: "scale"; to: 0.94; duration: 160; easing.type: Easing.InCubic }
                onFinished: batteryMonitor.isOpen = false
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Rectangle {
                    width: 36
                    height: 36
                    radius: 10
                    color: "#2e3440"
                    border.width: 1
                    border.color: batteryMonitor.bannerAccent

                    Text {
                        anchors.centerIn: parent
                        text: batteryMonitor.bannerIcon
                        color: batteryMonitor.bannerAccent
                        font.family: batteryMonitor.appFont
                        font.pixelSize: 18
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: batteryMonitor.bannerTitle
                            color: "#eceff4"
                            font.family: batteryMonitor.appFont
                            font.pixelSize: 12
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: batteryMonitor.bannerPercent + "%"
                            color: batteryMonitor.bannerAccent
                            font.family: batteryMonitor.appFont
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: batteryMonitor.bannerBody
                        color: "#d8dee9"
                        font.family: batteryMonitor.appFont
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 4
                        radius: 2
                        color: "#3b4252"

                        Rectangle {
                            width: parent.width * (Math.min(100, Math.max(0, batteryMonitor.bannerPercent)) / 100)
                            height: parent.height
                            radius: 2
                            color: batteryMonitor.bannerAccent
                            Behavior on width { NumberAnimation { duration: 120 } }
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    hideTimer.stop()
                    openAnim.stop()
                    closeAnim.restart()
                }
            }
        }
    }
}
