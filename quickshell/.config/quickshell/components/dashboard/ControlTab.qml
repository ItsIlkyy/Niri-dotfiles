import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Io

FocusScope {
    id: root

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool isActive: false
    property bool doNotDisturb: false
    property bool keepScreenOn: false
    signal toggleDnd()
    signal toggleKeepScreenOn()
    signal requestClose()

    property string uptimeStr: "..."
    property int brightPercent: 50
    property bool bluetoothOn: true
    property int pendingPowerIdx: -1 // 11: Suspend, 12: Reboot, 13: Power Off

    // Clock + calendar card state
    property string clockHour: "--"
    property string clockMinute: "--"
    property string clockDayLabel: ""
    property int calYear: new Date().getFullYear()
    property int calMonth: new Date().getMonth()
    property var calDays: []
    property string todayKey: ""

    readonly property var calMonthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var calShortDays: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var calWeekDays: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

    // Keyboard focus map:
    // 0: Prev | 1: Play/Pause | 2: Next
    // 3: Volume bar | 4: Brightness bar
    // 5: Bluetooth | 6: Keep Screen On | 7: DND
    // 8: Wallpapers | 9: Screenshot | 10: Lock
    // 11: Suspend | 12: Reboot | 13: Power Off
    property int focusIdx: 5

    // Spatial layout of every focusable item (col, row)
    readonly property var focusPoints: [
        { i: 5,  x: 0, y: 0 }, { i: 6,  x: 1, y: 0 }, { i: 7,  x: 2, y: 0 },
        { i: 8,  x: 0, y: 1 }, { i: 9,  x: 1, y: 1 }, { i: 10, x: 2, y: 1 },
        { i: 3,  x: 0, y: 2 }, { i: 4,  x: 1, y: 2 },
        { i: 0,  x: 3, y: 2 }, { i: 1,  x: 4, y: 2 }, { i: 2,  x: 5, y: 2 },
        { i: 11, x: 3, y: 3 }, { i: 12, x: 4, y: 3 }, { i: 13, x: 5, y: 3 }
    ]

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property int volPercent: sink?.audio ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool volMuted: sink?.audio?.muted ?? false

    readonly property var players: Mpris.players.values
    readonly property var activePlayer: {
        for (let i = 0; i < players.length; i++) {
            if (players[i].playbackState === MprisPlaybackState.Playing) return players[i]
        }
        return players.length > 0 ? players[0] : null
    }

    Timer {
        id: confirmPowerTimer
        interval: 3000
        repeat: false
        onTriggered: root.pendingPowerIdx = -1
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updateClock()
    }

    function updateClock() {
        let now = new Date()
        root.clockHour = String(now.getHours()).padStart(2, "0")
        root.clockMinute = String(now.getMinutes()).padStart(2, "0")
        root.clockDayLabel = root.calShortDays[now.getDay()] + ", " + now.getDate()

        let key = now.getFullYear() + "-" + now.getMonth() + "-" + now.getDate()
        if (root.todayKey !== key) {
            root.todayKey = key
            root.calYear = now.getFullYear()
            root.calMonth = now.getMonth()
            root.buildCalendar()
        }
    }

    function buildCalendar() {
        let now = new Date()
        let todayY = now.getFullYear()
        let todayM = now.getMonth()
        let todayD = now.getDate()

        let firstDow = new Date(root.calYear, root.calMonth, 1).getDay()
        let daysInMonth = new Date(root.calYear, root.calMonth + 1, 0).getDate()
        let daysInPrev = new Date(root.calYear, root.calMonth, 0).getDate()

        let cells = []
        for (let i = firstDow - 1; i >= 0; i--) {
            cells.push({ day: daysInPrev - i, inMonth: false, isToday: false })
        }
        for (let d = 1; d <= daysInMonth; d++) {
            cells.push({
                day: d,
                inMonth: true,
                isToday: (root.calYear === todayY && root.calMonth === todayM && d === todayD)
            })
        }
        let nextDay = 1
        while (cells.length < 42) {
            cells.push({ day: nextDay++, inMonth: false, isToday: false })
        }
        root.calDays = cells
    }

    function shiftCalMonth(delta) {
        let m = root.calMonth + delta
        let y = root.calYear
        if (m < 0) { m = 11; y -= 1 }
        else if (m > 11) { m = 0; y += 1 }
        root.calMonth = m
        root.calYear = y
        root.buildCalendar()
    }

    function resetCalToday() {
        let now = new Date()
        root.calYear = now.getFullYear()
        root.calMonth = now.getMonth()
        root.buildCalendar()
    }

    function clearPendingPower() {
        root.pendingPowerIdx = -1
        confirmPowerTimer.stop()
    }

    function handlePowerAction(idx, cmd) {
        if (root.pendingPowerIdx !== idx) {
            root.pendingPowerIdx = idx
            confirmPowerTimer.restart()
            return
        }
        root.clearPendingPower()
        if (idx === 11) root.requestClose()
        Quickshell.execDetached(cmd)
    }

    function focusPowerOff() {
        focusIdx = 13
        pendingPowerIdx = 13
        confirmPowerTimer.restart()
        forceActiveFocus()
    }

    function adjustVolume(delta) {
        if (!root.sink?.audio) return
        root.sink.audio.volume = Math.max(0.0, Math.min(1.0, root.sink.audio.volume + delta))
    }

    function adjustBrightness(delta) {
        let next = Math.max(5, Math.min(100, root.brightPercent + delta))
        root.brightPercent = next
        Quickshell.execDetached(["brightnessctl", "set", next + "%"])
    }

    function activateFocused() {
        if (focusIdx === 0) {
            root.clearPendingPower()
            if (root.activePlayer?.canGoPrevious) root.activePlayer.previous()
        } else if (focusIdx === 1) {
            root.clearPendingPower()
            if (root.activePlayer?.canControl) root.activePlayer.togglePlaying()
        } else if (focusIdx === 2) {
            root.clearPendingPower()
            if (root.activePlayer?.canGoNext) root.activePlayer.next()
        } else if (focusIdx === 3) {
            root.clearPendingPower()
            if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
        } else if (focusIdx === 5) {
            root.clearPendingPower()
            root.bluetoothOn = !root.bluetoothOn
            Quickshell.execDetached(["bluetoothctl", "power", root.bluetoothOn ? "on" : "off"])
        } else if (focusIdx === 6) {
            root.clearPendingPower()
            root.toggleKeepScreenOn()
        } else if (focusIdx === 7) {
            root.clearPendingPower()
            root.toggleDnd()
        } else if (focusIdx === 8) {
            root.clearPendingPower()
            root.requestClose()
            Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "toggle"])
        } else if (focusIdx === 9) {
            root.clearPendingPower()
            root.requestClose()
            Quickshell.execDetached(["niri", "msg", "action", "screenshot"])
        } else if (focusIdx === 10) {
            root.clearPendingPower()
            root.requestClose()
            Quickshell.execDetached(["qs", "ipc", "call", "lockscreen", "lock"])
        } else if (focusIdx === 11) {
            handlePowerAction(11, ["systemctl", "suspend"])
        } else if (focusIdx === 12) {
            handlePowerAction(12, ["systemctl", "reboot"])
        } else if (focusIdx === 13) {
            handlePowerAction(13, ["systemctl", "poweroff"])
        }
    }

    // Spatial navigation across the card grid
    function moveFocus(dx, dy) {
        let cur = null
        for (let k = 0; k < root.focusPoints.length; k++) {
            if (root.focusPoints[k].i === root.focusIdx) cur = root.focusPoints[k]
        }
        if (!cur) return
        let best = -1
        let bestScore = 1e9
        for (let k = 0; k < root.focusPoints.length; k++) {
            let p = root.focusPoints[k]
            if (p.i === cur.i) continue
            let ddx = p.x - cur.x
            let ddy = p.y - cur.y
            if (dx !== 0 && Math.sign(ddx) !== dx) continue
            if (dy !== 0 && Math.sign(ddy) !== dy) continue
            let score = dx !== 0
                ? Math.abs(ddx) + Math.abs(ddy) * 2.5
                : Math.abs(ddy) + Math.abs(ddx) * 2.5
            if (score < bestScore) {
                bestScore = score
                best = p.i
            }
        }
        if (best >= 0) root.focusIdx = best
    }

    Keys.onPressed: event => {
        if (event.modifiers & Qt.AltModifier) return
        if (event.key === Qt.Key_Escape && root.pendingPowerIdx !== -1) {
            root.clearPendingPower()
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
            root.moveFocus(-1, 0)
            event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
            root.moveFocus(1, 0)
            event.accepted = true
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            if (root.focusIdx === 3) root.adjustVolume(0.05)
            else if (root.focusIdx === 4) root.adjustBrightness(5)
            else root.moveFocus(0, -1)
            event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            if (root.focusIdx === 3) root.adjustVolume(-0.05)
            else if (root.focusIdx === 4) root.adjustBrightness(-5)
            else root.moveFocus(0, 1)
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.activateFocused()
            event.accepted = true
        } else if (event.key === Qt.Key_M) {
            if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
            event.accepted = true
        }
    }

    PwObjectTracker {
        objects: [root.sink]
    }

    onIsActiveChanged: {
        if (isActive) {
            infoProc.running = false
            infoProc.running = true
        } else {
            root.clearPendingPower()
        }
    }

    Process {
        id: infoProc
        running: true
        command: [
            "sh", "-c",
            "up=$(uptime -p 2>/dev/null | sed 's/^up //'); " +
            "bri=$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$4); print $4}'); " +
            "bt=$(bluetoothctl show 2>/dev/null | awk '/Powered:/ {print $2}'); " +
            "printf '%s|%s|%s\\n' \"$up\" \"$bri\" \"$bt\""
        ]
        stdout: SplitParser {
            onRead: data => {
                let p = data.trim().split("|")
                if (p.length >= 3) {
                    if (p[0]) root.uptimeStr = p[0]
                    let b = parseInt(p[1])
                    if (!isNaN(b)) root.brightPercent = b
                    if (p[2] === "yes" || p[2] === "no") {
                        root.bluetoothOn = (p[2] === "yes")
                    }
                }
            }
        }
    }

    Process {
        id: brightReadProc
        command: ["sh", "-c", "brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$4); print $4}'"]
        stdout: SplitParser {
            onRead: data => {
                let val = parseInt(data.trim())
                if (!isNaN(val)) root.brightPercent = val
            }
        }
    }

    Process {
        id: brightWatchProc
        running: root.isActive
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=backlight"]
        stdout: SplitParser {
            onRead: data => {
                if (data.indexOf("change") !== -1) {
                    brightReadProc.running = false
                    brightReadProc.running = true
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // =========================================================
        // CARD GRID
        // =========================================================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // -------------------------------------------------
            // LEFT AREA: top row (System + Toggles) / bottom row (Clock + Calendar + Mixer)
            // -------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // ============ TOP ROW ============
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 148
                    Layout.maximumHeight: 148
                    spacing: 10

                    // System Card
                    Rectangle {
                        Layout.preferredWidth: 220
                        Layout.fillHeight: true
                        radius: 14
                        color: "#363e4d"
                        border.width: 1
                        border.color: "#526078"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    width: 48
                                    height: 48
                                    radius: 12
                                    color: "#434d61"
                                    border.width: 1
                                    border.color: "#88c0d0"

                                    Text {
                                        anchors.centerIn: parent
                                        text: ""
                                        color: "#88c0d0"
                                        font.family: root.appFont
                                        font.pixelSize: 22
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: "System"
                                        color: "#eceff4"
                                        font.family: root.appFont
                                        font.pixelSize: 14
                                        font.bold: true
                                    }
                                    Text {
                                        text: "Arch Linux • Niri"
                                        color: "#88c0d0"
                                        font.family: root.appFont
                                        font.pixelSize: 11
                                    }
                                    Text {
                                        text: "ThinkPad L14 Gen 1"
                                        color: "#aab6cc"
                                        font.family: root.appFont
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 28
                                radius: 8
                                color: "#3e4859"
                                border.width: 1
                                border.color: "#6b8a76"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 6

                                    Text {
                                        text: "󰥔"
                                        color: "#a3be8c"
                                        font.family: root.appFont
                                        font.pixelSize: 12
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: "Uptime: " + root.uptimeStr
                                        color: "#e5e9f0"
                                        font.family: root.appFont
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }

                    // Quick Toggles (3 cols x 2 rows)
                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 3
                        rowSpacing: 10
                        columnSpacing: 10

                        // 5. Bluetooth (Cyan)
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: 12
                            color: root.bluetoothOn ? "#3b495c" : "#353c4a"
                            border.width: root.focusIdx === 5 ? 1.5 : 1
                            border.color: root.focusIdx === 5 ? "#88c0d0" : (root.bluetoothOn ? "#739eb0" : "#526078")
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text {
                                    text: root.bluetoothOn ? "󰂯" : "󰂲"
                                    color: root.bluetoothOn ? "#88c0d0" : "#aab6cc"
                                    font.family: root.appFont; font.pixelSize: 18
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { Layout.fillWidth: true; text: "Bluetooth"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                    Text {
                                        text: root.bluetoothOn ? "On" : "Off"
                                        color: root.bluetoothOn ? "#88c0d0" : "#aab6cc"
                                        font.family: root.appFont; font.pixelSize: 10
                                   ; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 5; root.activateFocused() }
                            }
                        }

                        // 6. Keep Screen On (Amber / Gold)
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: 12
                            color: root.keepScreenOn ? "#47443b" : "#353c4a"
                            border.width: root.focusIdx === 6 ? 1.5 : 1
                            border.color: root.focusIdx === 6 ? "#ebcb8b" : (root.keepScreenOn ? "#b59d6c" : "#526078")
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text {
                                    text: root.keepScreenOn ? "󰅶" : "󰛊"
                                    color: root.keepScreenOn ? "#ebcb8b" : "#d0b885"
                                    font.family: root.appFont; font.pixelSize: 18
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { Layout.fillWidth: true; text: "Keep Awake"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                    Text {
                                        text: root.keepScreenOn ? "Active" : "Off"
                                        color: root.keepScreenOn ? "#ebcb8b" : "#aab6cc"
                                        font.family: root.appFont; font.pixelSize: 10
                                   ; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 6; root.activateFocused() }
                            }
                        }

                        // 7. Do Not Disturb (Purple)
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: 12
                            color: root.doNotDisturb ? "#433c54" : "#353c4a"
                            border.width: root.focusIdx === 7 ? 1.5 : 1
                            border.color: root.focusIdx === 7 ? "#b48ead" : (root.doNotDisturb ? "#9c7a96" : "#526078")
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text {
                                    text: root.doNotDisturb ? "󰂛" : "󰂚"
                                    color: root.doNotDisturb ? "#b48ead" : "#a892b5"
                                    font.family: root.appFont; font.pixelSize: 18
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { Layout.fillWidth: true; text: "Do Not Disturb"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                    Text {
                                        text: root.doNotDisturb ? "Enabled" : "Disabled"
                                        color: root.doNotDisturb ? "#c8a3c2" : "#aab6cc"
                                        font.family: root.appFont; font.pixelSize: 10
                                   ; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 7; root.activateFocused() }
                            }
                        }

                        // 8. Wallpaper (Green)
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: 12
                            color: (wallM.containsMouse || root.focusIdx === 8) ? "#3e4d46" : "#353c4a"
                            border.width: root.focusIdx === 8 ? 1.5 : 1
                            border.color: root.focusIdx === 8 ? "#a3be8c" : "#526078"
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text {
                                    text: "󰸉"; color: "#a3be8c"
                                    font.family: root.appFont; font.pixelSize: 18
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { Layout.fillWidth: true; text: "Wallpapers"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                    Text { text: "Change background"; color: "#b5cca3"; font.family: root.appFont; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                            }
                            MouseArea {
                                id: wallM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 8; root.activateFocused() }
                            }
                        }

                        // 9. Screenshot (Ice Blue)
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: 12
                            color: (ssM.containsMouse || root.focusIdx === 9) ? "#3b485c" : "#353c4a"
                            border.width: root.focusIdx === 9 ? 1.5 : 1
                            border.color: root.focusIdx === 9 ? "#81a1c1" : "#526078"
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text {
                                    text: "󰄀"; color: "#81a1c1"
                                    font.family: root.appFont; font.pixelSize: 18
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { Layout.fillWidth: true; text: "Screenshot"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                    Text { text: "Capture screen"; color: "#a8c0d9"; font.family: root.appFont; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                            }
                            MouseArea {
                                id: ssM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 9; root.activateFocused() }
                            }
                        }

                        // 10. Lock (Cyan)
                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: 12
                            color: (lockM.containsMouse || root.focusIdx === 10) ? "#3b4c57" : "#353c4a"
                            border.width: root.focusIdx === 10 ? 1.5 : 1
                            border.color: root.focusIdx === 10 ? "#88c0d0" : "#526078"
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text {
                                    text: "󰌾"; color: "#88c0d0"
                                    font.family: root.appFont; font.pixelSize: 18
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { Layout.fillWidth: true; text: "Lock"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight }
                                    Text { text: "Lock screen"; color: "#a7ccd6"; font.family: root.appFont; font.pixelSize: 10; Layout.fillWidth: true; elide: Text.ElideRight }
                                }
                            }
                            MouseArea {
                                id: lockM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 10; root.activateFocused() }
                            }
                        }
                    }
                }

                // ============ BOTTOM ROW: Clock / Calendar / Mixer ============
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    // Clock Card
                    Rectangle {
                        Layout.preferredWidth: 118
                        Layout.fillHeight: true
                        radius: 14
                        color: "#363e4d"
                        border.width: 1
                        border.color: "#526078"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 0

                            Item { Layout.fillHeight: true }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.clockHour
                                color: "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 34
                                font.bold: true
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "• • •"
                                color: root.volMuted ? "#bf616a" : "#88c0d0"
                                font.family: root.appFont
                                font.pixelSize: 10
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.clockMinute
                                color: "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 34
                                font.bold: true
                            }
                            Item { height: 10 }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.clockDayLabel
                                color: "#a3be8c"
                                font.family: root.appFont
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Item { Layout.fillHeight: true }
                        }
                    }

                    // Calendar Card
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 14
                        color: "#363e4d"
                        border.width: 1
                        border.color: "#526078"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: root.calMonthNames[root.calMonth] + " " + root.calYear
                                    color: "#eceff4"
                                    font.family: root.appFont
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    width: 24; height: 24; radius: 7
                                    color: prevCalM.containsMouse ? "#434c5e" : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅁"
                                        color: "#88c0d0"
                                        font.family: root.appFont
                                        font.pixelSize: 12
                                    }
                                    MouseArea {
                                        id: prevCalM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.shiftCalMonth(-1)
                                    }
                                }
                                Rectangle {
                                    width: 24; height: 24; radius: 7
                                    color: nextCalM.containsMouse ? "#434c5e" : "transparent"
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅂"
                                        color: "#88c0d0"
                                        font.family: root.appFont
                                        font.pixelSize: 12
                                    }
                                    MouseArea {
                                        id: nextCalM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.shiftCalMonth(1)
                                    }
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 7
                                columnSpacing: 4

                                Repeater {
                                    model: root.calWeekDays
                                    Item {
                                        Layout.fillWidth: true
                                        height: 16
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData
                                            color: (index === 0 || index === 6) ? "#81a1c1" : "#8f9bb3"
                                            font.family: root.appFont
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                    }
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                columns: 7
                                columnSpacing: 4
                                rowSpacing: 4

                                Repeater {
                                    model: root.calDays
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 7
                                        color: modelData.isToday
                                               ? "#a3be8c"
                                               : (calCellM.containsMouse && modelData.inMonth ? "#3b4252" : "transparent")
                                        Behavior on color { ColorAnimation { duration: 90 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "" + modelData.day
                                            color: modelData.isToday
                                                   ? "#242933"
                                                   : (modelData.inMonth ? "#eceff4" : "#4c566a")
                                            font.family: root.appFont
                                            font.pixelSize: 11
                                            font.bold: modelData.isToday
                                        }

                                        MouseArea {
                                            id: calCellM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            onClicked: root.resetCalToday()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Mixer Card (vertical Volume + Brightness bars)
                    Rectangle {
                        Layout.preferredWidth: 128
                        Layout.fillHeight: true
                        radius: 14
                        color: "#363e4d"
                        border.width: (root.focusIdx === 3 || root.focusIdx === 4) ? 1.5 : 1
                        border.color: (root.focusIdx === 3 || root.focusIdx === 4) ? "#88c0d0" : "#526078"
                        Behavior on border.color { ColorAnimation { duration: 130 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 10

                            // Volume bar (focus 3)
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 6

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.volPercent + "%"
                                    color: root.volMuted ? "#bf616a" : "#88c0d0"
                                    font.family: root.appFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Item {
                                    id: volTrack
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        id: volBg
                                        anchors.centerIn: parent
                                        width: 18
                                        height: parent.height
                                        radius: 9
                                        color: "#2b3442"
                                        border.width: 1
                                        border.color: root.focusIdx === 3 ? "#88c0d0" : "#526078"
                                        Behavior on border.color { ColorAnimation { duration: 130 } }

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width
                                            height: Math.max(18, parent.height * Math.min(1.0, root.volPercent / 100.0))
                                            radius: 9
                                            color: root.volMuted ? "#bf616a" : "#88c0d0"
                                            Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: mouse => { root.focusIdx = 3; setVol(mouse.y) }
                                        onPositionChanged: mouse => { if (pressed) setVol(mouse.y) }
                                        onWheel: wheel => {
                                            root.focusIdx = 3
                                            root.adjustVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                                        }
                                        function setVol(my) {
                                            if (!root.sink?.audio) return
                                            let ratio = Math.max(0.0, Math.min(1.0, 1.0 - (my / volTrack.height)))
                                            root.sink.audio.volume = ratio
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.volMuted ? "󰝟" : "󰕾"
                                    color: root.volMuted ? "#bf616a" : "#88c0d0"
                                    font.family: root.appFont
                                    font.pixelSize: 16
                                }
                            }

                            // Brightness bar (focus 4)
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 6

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.brightPercent + "%"
                                    color: "#ebcb8b"
                                    font.family: root.appFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Item {
                                    id: briTrack
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        id: briBg
                                        anchors.centerIn: parent
                                        width: 18
                                        height: parent.height
                                        radius: 9
                                        color: "#2b3442"
                                        border.width: 1
                                        border.color: root.focusIdx === 4 ? "#ebcb8b" : "#526078"
                                        Behavior on border.color { ColorAnimation { duration: 130 } }

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: parent.width
                                            height: Math.max(18, parent.height * Math.min(1.0, root.brightPercent / 100.0))
                                            radius: 9
                                            color: "#ebcb8b"
                                            Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: mouse => { root.focusIdx = 4; setBri(mouse.y) }
                                        onPositionChanged: mouse => { if (pressed) setBri(mouse.y) }
                                        onWheel: wheel => {
                                            root.focusIdx = 4
                                            root.adjustBrightness(wheel.angleDelta.y > 0 ? 5 : -5)
                                        }
                                        function setBri(my) {
                                            let ratio = Math.max(0.05, Math.min(1.0, 1.0 - (my / briTrack.height)))
                                            let pct = Math.round(ratio * 100)
                                            root.brightPercent = pct
                                            Quickshell.execDetached(["brightnessctl", "set", pct + "%"])
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "󰃠"
                                    color: "#ebcb8b"
                                    font.family: root.appFont
                                    font.pixelSize: 16
                                }
                            }
                        }
                    }
                }
            }

            // -------------------------------------------------
            // RIGHT COLUMN: Media Card (full height)
            // -------------------------------------------------
            Rectangle {
                Layout.preferredWidth: 252
                Layout.fillHeight: true
                radius: 14
                color: "#363e4d"
                border.width: (root.focusIdx <= 2) ? 1.5 : 1
                border.color: (root.focusIdx <= 2) ? "#b48ead" : (root.activePlayer ? "#b48ead" : "#526078")
                Behavior on border.color { ColorAnimation { duration: 130 } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 224
                        Layout.preferredHeight: 224
                        radius: 12
                        color: "#434d61"
                        border.width: 1
                        border.color: root.activePlayer ? "#b48ead" : "#62718c"
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: root.activePlayer?.trackArtUrl ?? ""
                            fillMode: Image.PreserveAspectCrop
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰎈"
                            color: "#b48ead"
                            font.family: root.appFont
                            font.pixelSize: 40
                            visible: !root.activePlayer || !root.activePlayer.trackArtUrl
                        }
                    }

                    Item { height: 4 }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.activePlayer?.trackTitle || "No Media Playing"
                        color: "#eceff4"
                        font.family: root.appFont
                        font.pixelSize: 13
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.activePlayer?.trackArtist || "Start Spotify, mpv, or browser"
                        color: "#aab6cc"
                        font.family: root.appFont
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        visible: text.length > 0
                        text: root.activePlayer ? (root.activePlayer.trackAlbum || "") : ""
                        color: "#7b88a1"
                        font.family: root.appFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true }

                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 10

                        Rectangle {
                            width: 36; height: 34; radius: 9
                            color: (prevM.containsMouse || root.focusIdx === 0) ? "#4c576e" : "#40495c"
                            border.width: root.focusIdx === 0 ? 1.5 : 1
                            border.color: root.focusIdx === 0 ? "#88c0d0" : "#5b6982"
                            opacity: root.activePlayer ? 1.0 : 0.65
                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }

                            Text {
                                anchors.centerIn: parent; text: "󰒮"; color: "#88c0d0"
                                font.family: root.appFont; font.pixelSize: 15
                            }
                            MouseArea {
                                id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 0; root.activateFocused() }
                            }
                        }

                        Rectangle {
                            width: 46; height: 34; radius: 9
                            color: (playM.containsMouse || root.focusIdx === 1) ? "#b48ead" : "#88c0d0"
                            border.width: root.focusIdx === 1 ? 1.5 : 0
                            border.color: "#eceff4"
                            opacity: root.activePlayer ? 1.0 : 0.75
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Text {
                                anchors.centerIn: parent
                                text: (root.activePlayer?.playbackState === MprisPlaybackState.Playing) ? "󰏤" : "󰐊"
                                color: "#242933"; font.family: root.appFont; font.pixelSize: 17
                            }
                            MouseArea {
                                id: playM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 1; root.activateFocused() }
                            }
                        }

                        Rectangle {
                            width: 36; height: 34; radius: 9
                            color: (nextM.containsMouse || root.focusIdx === 2) ? "#4c576e" : "#40495c"
                            border.width: root.focusIdx === 2 ? 1.5 : 1
                            border.color: root.focusIdx === 2 ? "#81a1c1" : "#5b6982"
                            opacity: root.activePlayer ? 1.0 : 0.65
                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }

                            Text {
                                anchors.centerIn: parent; text: "󰒭"; color: "#81a1c1"
                                font.family: root.appFont; font.pixelSize: 15
                            }
                            MouseArea {
                                id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.focusIdx = 2; root.activateFocused() }
                            }
                        }
                    }

                    Item { height: 2 }
                }
            }
        }

        // =========================================================
        // POWER PILLS (11..13)
        // =========================================================
        Row {
            Layout.alignment: Qt.AlignRight
            spacing: 8

            // 11. Suspend
            Rectangle {
                id: susPill
                readonly property bool isConfirming: root.pendingPowerIdx === 11
                readonly property bool isFocused: root.focusIdx === 11 || susM.containsMouse
                height: 34
                width: susRow.implicitWidth + 22
                radius: 11
                color: isConfirming ? "#88c0d0" : (isFocused ? "#4e6378" : "#424f61")
                border.width: isConfirming ? 1.5 : 1
                border.color: (isConfirming || isFocused) ? "#88c0d0" : "#6c889e"
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Row {
                    id: susRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰤄"
                        color: susPill.isConfirming ? "#242933" : "#9ad1e0"
                        font.family: root.appFont
                        font.pixelSize: 15
                    }
                    Text {
                        text: susPill.isConfirming ? "Confirm Suspend?" : "Suspend"
                        color: susPill.isConfirming ? "#242933" : "#eceff4"
                        font.family: root.appFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                MouseArea {
                    id: susM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 11; root.activateFocused() }
                }
            }

            // 12. Reboot
            Rectangle {
                id: rebPill
                readonly property bool isConfirming: root.pendingPowerIdx === 12
                readonly property bool isFocused: root.focusIdx === 12 || rebM.containsMouse
                height: 34
                width: rebRow.implicitWidth + 22
                radius: 11
                color: isConfirming ? "#ebcb8b" : (isFocused ? "#5c5544" : "#4d483b")
                border.width: isConfirming ? 1.5 : 1
                border.color: (isConfirming || isFocused) ? "#ebcb8b" : "#9c8a62"
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Row {
                    id: rebRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰜉"
                        color: rebPill.isConfirming ? "#242933" : "#f2d497"
                        font.family: root.appFont
                        font.pixelSize: 15
                    }
                    Text {
                        text: rebPill.isConfirming ? "Confirm Reboot?" : "Reboot"
                        color: rebPill.isConfirming ? "#242933" : "#eceff4"
                        font.family: root.appFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                MouseArea {
                    id: rebM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 12; root.activateFocused() }
                }
            }

            // 13. Power Off
            Rectangle {
                id: offPill
                readonly property bool isConfirming: root.pendingPowerIdx === 13
                readonly property bool isFocused: root.focusIdx === 13 || offM.containsMouse
                height: 34
                width: offRow.implicitWidth + 22
                radius: 11
                color: isConfirming ? "#bf616a" : (isFocused ? "#5e4147" : "#4e3a3f")
                border.width: isConfirming ? 1.5 : 1
                border.color: (isConfirming || isFocused) ? "#bf616a" : "#9e5c66"
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Row {
                    id: offRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰐥"
                        color: offPill.isConfirming ? "#242933" : "#d97781"
                        font.family: root.appFont
                        font.pixelSize: 15
                    }
                    Text {
                        text: offPill.isConfirming ? "Confirm Power Off?" : "Power Off"
                        color: offPill.isConfirming ? "#242933" : "#eceff4"
                        font.family: root.appFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                MouseArea {
                    id: offM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 13; root.activateFocused() }
                }
            }
        }
    }
}
