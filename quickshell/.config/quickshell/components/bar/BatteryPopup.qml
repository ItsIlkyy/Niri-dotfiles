import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import Quickshell.Wayland
import Quickshell.Services.UPower
import Quickshell.Io

PanelWindow {
    id: batWindow

    property string appFont: "FiraCode Nerd Font"

    // Color palette


    property bool isOpen: false
    property string tunedProfile: "throughput-performance"

    // Sysfs telemetry state
    property string powerWatts: "0.0 W"
    property string healthPercent: "100%"
    property string cycleCount: "—"
    property string chargeLimit: "100%"

    readonly property var dev: UPower.displayDevice
    readonly property int pct: dev ? Math.round(dev.percentage * 100) : 0
    readonly property bool isCharging: dev ? (dev.state === UPowerDeviceState.Charging) : false
    readonly property bool isFull: dev ? (dev.state === UPowerDeviceState.FullyCharged || pct >= 100) : false

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins {
        bottom: 0
        left: 0
    }
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function stateLabel() {
        if (!dev || !dev.ready) return "Unavailable"
        if (dev.state === UPowerDeviceState.Charging) return "Charging"
        if (dev.state === UPowerDeviceState.Discharging) return "Discharging"
        if (dev.state === UPowerDeviceState.FullyCharged) return "Fully Charged"
        if (dev.state === UPowerDeviceState.PendingCharge) return "Plugged In (Paused)"
        return "On AC Power"
    }

    function accentColor() {
        if (isCharging || isFull) return "#a3be8c"
        if (pct <= 20) return "#bf616a"
        if (pct <= 40) return "#ebcb8b"
        return "#88c0d0"
    }

    function formatDuration(seconds) {
        if (!seconds || seconds <= 0) return "—"
        let mins = Math.round(seconds / 60)
        let h = Math.floor(mins / 60)
        let m = mins % 60
        if (h > 0) return h + "h " + m + "m"
        return m + "m"
    }

    function timeRemainingLabel() {
        if (!dev) return "—"
        if (isCharging) return formatDuration(dev.timeToFull) + " to full"
        if (dev.state === UPowerDeviceState.Discharging) return formatDuration(dev.timeToEmpty) + " left"
        return "AC Connected"
    }

    function setTunedProfile(profile) {
        if (tunedProfile === profile) return
        tunedProfile = profile
        tunedSetProc.command = ["tuned-adm", "profile", profile]
        tunedSetProc.running = false
        tunedSetProc.running = true
    }

    function open() {
        if (isOpen) return
        closeAnim.stop()
        sysfsProc.running = false
        sysfsProc.running = true
        tunedReadProc.running = false
        tunedReadProc.running = true
        isOpen = true
        openAnim.restart()
        cardFocus.forceActiveFocus()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    // --- Read power draw, health, cycle count & charge limit from sysfs ---
    Process {
        id: sysfsProc
        running: true
        command: [
            "sh", "-c",
            "bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1); " +
            "[ -z \"$bat\" ] && exit 0; " +
            "pw=$(cat \"$bat/power_now\" 2>/dev/null || echo 0); " +
            "if [ \"$pw\" -eq 0 ] 2>/dev/null; then " +
            "  cn=$(cat \"$bat/current_now\" 2>/dev/null || echo 0); " +
            "  vn=$(cat \"$bat/voltage_now\" 2>/dev/null || echo 0); " +
            "  w=$(awk -v c=\"$cn\" -v v=\"$vn\" 'BEGIN { printf \"%.1f W\", (c*v)/1e12 }'); " +
            "else " +
            "  w=$(awk -v p=\"$pw\" 'BEGIN { printf \"%.1f W\", p/1e6 }'); " +
            "fi; " +
            "ef=$(cat \"$bat/energy_full\" \"$bat/charge_full\" 2>/dev/null | head -n1 || echo 0); " +
            "ed=$(cat \"$bat/energy_full_design\" \"$bat/charge_full_design\" 2>/dev/null | head -n1 || echo 0); " +
            "hl=$(awk -v f=\"$ef\" -v d=\"$ed\" 'BEGIN { if (d>0) printf \"%.0f%%\", (f/d)*100; else print \"100%\" }'); " +
            "cy=$(cat \"$bat/cycle_count\" 2>/dev/null || echo '—'); " +
            "lim=$(cat \"$bat/charge_control_end_threshold\" 2>/dev/null || echo '100'); " +
            "printf '%s|%s|%s|%s%%\\n' \"$w\" \"$hl\" \"$cy\" \"$lim\""
        ]
        stdout: SplitParser {
            onRead: data => {
                let parts = data.trim().split("|")
                if (parts.length >= 4) {
                    batWindow.powerWatts = parts[0]
                    batWindow.healthPercent = parts[1]
                    batWindow.cycleCount = parts[2]
                    batWindow.chargeLimit = parts[3]
                }
            }
        }
    }

    // --- Read & Set active tuned profile ---
    Process {
        id: tunedReadProc
        running: true
        command: ["sh", "-c", "tuned-adm active 2>/dev/null | awk -F': ' '{print $2}'"]
        stdout: SplitParser {
            onRead: data => {
                let p = data.trim()
                if (p) batWindow.tunedProfile = p
            }
        }
    }

    Process {
        id: tunedSetProc
        onExited: {
            tunedReadProc.running = false
            tunedReadProc.running = true
        }
    }

    Timer {
        interval: 2500
        running: batWindow.visible
        repeat: true
        onTriggered: {
            sysfsProc.running = false
            sysfsProc.running = true
        }
    }

    // --- Pop-in Animation ---
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: cardFocus; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
        NumberAnimation { target: cardFocus; property: "scale"; from: 0.92; to: 1.0; duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
        NumberAnimation { target: cardFocus; property: "x"; from: -14; to: 0; duration: 180; easing.type: Easing.OutCubic }
        onFinished: cardFocus.forceActiveFocus()
    }

    // --- Pop-out Exit Animation ---
    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: cardFocus; property: "opacity"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: cardFocus; property: "scale"; to: 0.92; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: cardFocus; property: "x"; to: -14; duration: 140; easing.type: Easing.InCubic }
        onFinished: batWindow.isOpen = false
    }

    // Click outside card to close
    MouseArea {
        anchors.fill: parent
        onClicked: batWindow.close()
    }

    Rectangle {
        id: shadow
        x: 4
        y: parent.height - 304
        width: 316
        height: 300
        radius: 17
        color: "#00000066"
    }

    Rectangle {
        id: cardFocus
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        x: 0
        width: 308
        height: 292
        opacity: 0.0
        scale: 0.92
        transformOrigin: Item.Left
        radius: 14
        color: "transparent"
        border.width: 0
        clip: false
        focus: true

        MergedCardBg { side: "left"; radius: 14; fillet: 14; wallOverlap: 3; color: "#f22e3440" }

        MouseArea {
            anchors.fill: parent
            onClicked: cardFocus.forceActiveFocus()
        }

        Keys.onEscapePressed: batWindow.close()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // =================================================
            // 1. HEADER: Percentage, Status & Time Remaining
            // =================================================
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    width: 44
                    height: 44
                    radius: 10
                    color: "#3b4252"
                    border.width: 1
                    border.color: batWindow.accentColor()

                    Text {
                        anchors.centerIn: parent
                        text: batWindow.isCharging ? "󰂄" : (batWindow.pct <= 20 ? "󰁻" : (batWindow.pct <= 60 ? "󰁿" : "󰁹"))
                        color: batWindow.accentColor()
                        font.family: batWindow.appFont
                        font.pixelSize: 22
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: batWindow.pct + "%"
                            color: "#eceff4"
                            font.family: batWindow.appFont
                            font.pixelSize: 20
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            height: 22
                            width: statusBadgeText.implicitWidth + 14
                            radius: 11
                            color: "#3b4252"
                            border.width: 1
                            border.color: batWindow.accentColor()

                            Text {
                                id: statusBadgeText
                                anchors.centerIn: parent
                                text: batWindow.stateLabel()
                                color: batWindow.accentColor()
                                font.family: batWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    Text {
                        text: batWindow.timeRemainingLabel()
                        color: "#8f9bb3"
                        font.family: batWindow.appFont
                        font.pixelSize: 11
                    }
                }
            }

            // =================================================
            // 2. BATTERY PROGRESS BAR
            // =================================================
            Item {
                Layout.fillWidth: true
                height: 8

                Rectangle {
                    anchors.fill: parent
                    radius: 4
                    color: "#3b4252"
                }

                Rectangle {
                    height: parent.height
                    width: Math.max(8, parent.width * (Math.min(100, Math.max(0, batWindow.pct)) / 100.0))
                    radius: 4
                    color: batWindow.accentColor()
                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
            }

            // =================================================
            // 3. TELEMETRY STATS GRID (2x2)
            // =================================================
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 8
                columnSpacing: 8

                // Power Draw
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 9
                    color: "#3b4252"

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        spacing: 2

                        Text {
                            text: batWindow.isCharging ? "CHARGE RATE" : "POWER DRAW"
                            color: "#7b88a1"
                            font.family: batWindow.appFont
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Text {
                            text: batWindow.powerWatts
                            color: "#eceff4"
                            font.family: batWindow.appFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }
                }

                // Battery Health
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 9
                    color: "#3b4252"

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        spacing: 2

                        Text {
                            text: "HEALTH"
                            color: "#7b88a1"
                            font.family: batWindow.appFont
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Text {
                            text: batWindow.healthPercent
                            color: "#a3be8c"
                            font.family: batWindow.appFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }
                }

                // Charge Limit
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 9
                    color: "#3b4252"

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        spacing: 2

                        Text {
                            text: "MAX CHARGE"
                            color: "#7b88a1"
                            font.family: batWindow.appFont
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Text {
                            text: batWindow.chargeLimit
                            color: "#88c0d0"
                            font.family: batWindow.appFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }
                }

                // Cycle Count
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 9
                    color: "#3b4252"

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        spacing: 2

                        Text {
                            text: "CYCLES"
                            color: "#7b88a1"
                            font.family: batWindow.appFont
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Text {
                            text: batWindow.cycleCount
                            color: "#eceff4"
                            font.family: batWindow.appFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }
                }
            }

            // =================================================
            // 4. EMBEDDED TUNED PROFILE SWITCHER
            // =================================================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "POWER PROFILE (TUNED)"
                    color: "#7b88a1"
                    font.family: batWindow.appFont
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 0.8
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 40
                    radius: 10
                    color: "#242933"
                    border.width: 1
                    border.color: "#3b4252"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 4

                        // Option 1: Powersave
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            readonly property bool active: batWindow.tunedProfile === "powersave"
                            color: active ? "#3b4252" : (psMouse.containsMouse ? "#2e3440" : "transparent")
                            border.width: active ? 1 : 0
                            border.color: "#a3be8c"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰾆"
                                    color: parent.parent.active ? "#a3be8c" : "#8f9bb3"
                                    font.family: batWindow.appFont
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Save"
                                    color: parent.parent.active ? "#eceff4" : "#8f9bb3"
                                    font.family: batWindow.appFont
                                    font.pixelSize: 11
                                    font.bold: parent.parent.active
                                }
                            }

                            MouseArea {
                                id: psMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: batWindow.setTunedProfile("powersave")
                            }
                        }

                        // Option 2: Balanced
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            readonly property bool active: batWindow.tunedProfile === "balanced" || batWindow.tunedProfile === "balanced-battery"
                            color: active ? "#3b4252" : (balMouse.containsMouse ? "#2e3440" : "transparent")
                            border.width: active ? 1 : 0
                            border.color: "#88c0d0"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰾅"
                                    color: parent.parent.active ? "#88c0d0" : "#8f9bb3"
                                    font.family: batWindow.appFont
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Balance"
                                    color: parent.parent.active ? "#eceff4" : "#8f9bb3"
                                    font.family: batWindow.appFont
                                    font.pixelSize: 11
                                    font.bold: parent.parent.active
                                }
                            }

                            MouseArea {
                                id: balMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: batWindow.setTunedProfile("balanced")
                            }
                        }

                        // Option 3: Performance
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            readonly property bool active: batWindow.tunedProfile === "throughput-performance"
                            color: active ? "#3b4252" : (perfMouse.containsMouse ? "#2e3440" : "transparent")
                            border.width: active ? 1 : 0
                            border.color: "#bf616a"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰓅"
                                    color: parent.parent.active ? "#bf616a" : "#8f9bb3"
                                    font.family: batWindow.appFont
                                    font.pixelSize: 13
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Perf"
                                    color: parent.parent.active ? "#eceff4" : "#8f9bb3"
                                    font.family: batWindow.appFont
                                    font.pixelSize: 11
                                    font.bold: parent.parent.active
                                }
                            }

                            MouseArea {
                                id: perfMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: batWindow.setTunedProfile("throughput-performance")
                            }
                        }
                    }
                }
            }
        }
    }
}
