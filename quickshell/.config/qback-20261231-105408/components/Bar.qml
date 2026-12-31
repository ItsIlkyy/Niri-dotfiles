import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Io

PanelWindow {
    id: root
    signal openTimeTab(int tabIndex)
    signal toggleTray()
    signal toggleBattery()
    signal toggleDashboard()
    signal toggleWifi()
    signal toggleBluetooth()

    property bool wifiOpen: false
    property bool bluetoothOpen: false
    property bool trayOpen: false
    property bool batteryOpen: false

    property int barWidth: 48
    property color railBg: "#2e3440"
    property color railBorder: "#4c566a"
    property color cellBg: "#3b4252"
    property color cellHover: "#434c5e"
    property int cellRadius: 4

    anchors {
        top: true
        bottom: true
        left: true
    }
    implicitWidth: barWidth
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: barWidth
    color: "transparent"

    property string appFont: "FiraCode Nerd Font"
    property bool use24Hour: false
    property int brightPercent: 50
    property bool wifiConnected: true
    property var cavaBars: []

    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btPowered: btAdapter ? Boolean(btAdapter.enabled) : false
    readonly property bool btHasConnected: {
        let list = (btAdapter && btAdapter.devices && btAdapter.devices.values) ? btAdapter.devices.values : []
        for (let i = 0; i < list.length; i++) {
            if (list[i].connected) return true
        }
        return false
    }

    readonly property var volIcons: ["", "󰪞", "󰪟", "󰪠", "󰪡", "󰪢", "󰪣", "󰪤", "󰪥"]
    readonly property var brightIcons: ["󰃛", "󰃜", "󰃝", "󰃞", "󰃟", "󰃠"]

    // --- Event-driven PipeWire Audio (0ms sync with swayosd) ---
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property int volPercent: sink?.audio ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool volMuted: sink?.audio?.muted ?? false

    PwObjectTracker {
        objects: [root.sink]
    }

    function updateClock() {
        let now = new Date()
        let h = now.getHours()
        if (!use24Hour) {
            h = h % 12
            if (h === 0) h = 12
        }
        hourText.text = String(h).padStart(2, "0")
        minText.text = String(now.getMinutes()).padStart(2, "0")
        dayText.text = String(now.getDate()).padStart(2, "0")
        monthText.text = String(now.getMonth() + 1).padStart(2, "0")
    }

    function volumeIcon() {
        if (volMuted) return "󰝟"
        let idx = Math.min(8, Math.max(0, Math.round((volPercent / 100) * 8)))
        return volIcons[idx]
    }

    function brightnessIcon() {
        let idx = Math.min(5, Math.max(0, Math.round((brightPercent / 100) * 5)))
        return brightIcons[idx]
    }

    function bluetoothIcon() {
        if (!btPowered) return "󰂲"
        if (btHasConnected) return "󰂱"
        return "󰂯"
    }

    // --- Cava Raw Audio Stream (30 bars) ---
    Process {
        id: cavaProc
        running: true
        command: [
            "sh", "-c",
            "printf '[general]\\nbars = 30\\nframerate = 60\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 24\\n' | cava -p /dev/stdin"
        ]
        stdout: SplitParser {
            onRead: data => {
                let parts = data.trim().split(";")
                if (parts.length >= 30) {
                    let vals = []
                    for (let i = 0; i < 30; i++) {
                        vals.push(parseInt(parts[i]) || 0)
                    }
                    root.cavaBars = vals
                }
            }
        }
    }

    // --- Brightness (udev event-driven) ---
    Process {
        id: brightReadProc
        running: true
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
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=backlight"]
        stdout: SplitParser {
            onRead: data => {
                if (data.indexOf("change") !== -1) {
                    brightReadProc.running = true
                }
            }
        }
    }

    // --- Wi-Fi ---
    Process {
        id: wifiProc
        command: ["sh", "-c", "nmcli -t -f STATE g 2>/dev/null | grep -q connected && echo 1 || echo 0"]
        stdout: SplitParser {
            onRead: data => {
                root.wifiConnected = (data.trim() === "1")
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: wifiProc.running = true
    }

    // Flush-docked rail background + seam border
    Rectangle {
        anchors.fill: parent
        color: root.railBg

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: 1
            color: root.railBorder
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        anchors.leftMargin: 4
        anchors.rightMargin: 5
        spacing: 6

        // --- TOP 1: Clock ---
        Rectangle {
            Layout.fillWidth: true
            height: 70
            radius: root.cellRadius
            color: clockMouse.containsMouse ? root.cellHover : root.cellBg
            border.width: 1
            border.color: clockMouse.containsMouse ? "#88c0d0" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }
            Behavior on border.color { ColorAnimation { duration: 100 } }

            Column {
                anchors.centerIn: parent
                spacing: 2

                Text {
                    text: "󰥔"
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#ebcb8b"
                    font.family: root.appFont
                    font.pixelSize: 14
                }
                Text {
                    id: hourText
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#ebcb8b"
                    font.family: root.appFont
                    font.pixelSize: 13
                    font.bold: true
                }
                Text {
                    id: minText
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#ebcb8b"
                    font.family: root.appFont
                    font.pixelSize: 13
                    font.bold: true
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        root.use24Hour = !root.use24Hour
                        root.updateClock()
                    } else {
                        root.openTimeTab(0)
                    }
                }
            }
        }

        // --- TOP 2: Date ---
        Rectangle {
            Layout.fillWidth: true
            height: 70
            radius: root.cellRadius
            color: dateMouse.containsMouse ? root.cellHover : root.cellBg
            border.width: 1
            border.color: dateMouse.containsMouse ? "#a3be8c" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }
            Behavior on border.color { ColorAnimation { duration: 100 } }

            Column {
                anchors.centerIn: parent
                spacing: 2

                Text {
                    text: "󰃭"
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#a3be8c"
                    font.family: root.appFont
                    font.pixelSize: 14
                }
                Text {
                    id: dayText
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#a3be8c"
                    font.family: root.appFont
                    font.pixelSize: 13
                    font.bold: true
                }
                Text {
                    id: monthText
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#a3be8c"
                    font.family: root.appFont
                    font.pixelSize: 13
                    font.bold: true
                }
            }

            MouseArea {
                id: dateMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openTimeTab(1)
            }
        }

        Item { Layout.fillHeight: true }

        // --- CENTER: Cava Visualizer ---
        Rectangle {
            Layout.fillWidth: true
            height: 162
            radius: root.cellRadius
            color: cavaMouse.containsMouse ? root.cellHover : root.cellBg
            border.width: 1
            border.color: cavaMouse.containsMouse ? "#81a1c1" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }
            Behavior on border.color { ColorAnimation { duration: 100 } }

            Column {
                anchors.centerIn: parent
                spacing: 2

                Repeater {
                    model: 30
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 3
                        radius: 1
                        width: Math.max(3, root.cavaBars[index] || 0)
                        color: "#81a1c1"
                        Behavior on width { NumberAnimation { duration: 45 } }
                    }
                }
            }

            MouseArea {
                id: cavaMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleDashboard()
            }
        }

        Item { Layout.fillHeight: true }

        // --- System Tray Toggle ---
        Rectangle {
            Layout.fillWidth: true
            height: 36
            radius: root.cellRadius
            visible: SystemTray.items.values.length > 0
            color: (trayBtnMouse.containsMouse || root.trayOpen) ? root.cellHover : root.cellBg
            border.width: 1
            border.color: (trayBtnMouse.containsMouse || root.trayOpen) ? "#88c0d0" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }

            Text {
                anchors.centerIn: parent
                text: "󰅂"
                color: "#88c0d0"
                font.family: root.appFont
                font.pixelSize: 15
                rotation: root.trayOpen ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: trayBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleTray()
            }
        }

        // --- Volume ---
        Rectangle {
            Layout.fillWidth: true
            height: 36
            radius: root.cellRadius
            color: volMouse.containsMouse ? root.cellHover : root.cellBg
            border.width: 1
            border.color: volMouse.containsMouse ? "#81a1c1" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }

            Text {
                anchors.centerIn: parent
                text: root.volumeIcon()
                color: "#81a1c1"
                font.family: root.appFont
                font.pixelSize: 15
            }

            MouseArea {
                id: volMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                    } else {
                        Quickshell.execDetached(["qs", "ipc", "call", "audio", "toggle"])
                    }
                }
                onWheel: wheel => {
                    if (root.sink?.audio) {
                        let step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                        root.sink.audio.volume = Math.max(0.0, Math.min(1.0, root.sink.audio.volume + step))
                    }
                }
            }
        }

        // --- Brightness ---
        Rectangle {
            Layout.fillWidth: true
            height: 36
            radius: root.cellRadius
            color: brightMouse.containsMouse ? root.cellHover : root.cellBg
            border.width: 1
            border.color: brightMouse.containsMouse ? "#b48ead" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }

            Text {
                anchors.centerIn: parent
                text: root.brightnessIcon()
                color: "#b48ead"
                font.family: root.appFont
                font.pixelSize: 15
            }

            MouseArea {
                id: brightMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onWheel: wheel => {
                    let arg = wheel.angleDelta.y > 0 ? "+5%" : "5%-"
                    Quickshell.execDetached(["brightnessctl", "set", arg])
                }
            }
        }

        // --- Bluetooth ---
        Rectangle {
            Layout.fillWidth: true
            height: 36
            radius: root.cellRadius
            color: (btMouse.containsMouse || root.bluetoothOpen) ? root.cellHover : root.cellBg
            border.width: 1
            border.color: (btMouse.containsMouse || root.bluetoothOpen) ? "#88c0d0" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }

            Text {
                anchors.centerIn: parent
                text: root.bluetoothIcon()
                color: root.btPowered ? "#88c0d0" : "#7b88a1"
                font.family: root.appFont
                font.pixelSize: 15
            }

            MouseArea {
                id: btMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        if (root.btAdapter && root.btAdapter.enabled !== undefined) {
                            root.btAdapter.enabled = !root.btPowered
                        } else {
                            Quickshell.execDetached(["bluetoothctl", "power", root.btPowered ? "off" : "on"])
                        }
                    } else {
                        root.toggleBluetooth()
                    }
                }
            }
        }

        // --- Wi-Fi ---
        Rectangle {
            Layout.fillWidth: true
            height: 36
            radius: root.cellRadius
            color: (wifiMouse.containsMouse || root.wifiOpen) ? root.cellHover : root.cellBg
            border.width: 1
            border.color: (wifiMouse.containsMouse || root.wifiOpen) ? "#bf616a" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }

            Text {
                anchors.centerIn: parent
                text: root.wifiConnected ? "󰤨" : "󰤭"
                color: "#bf616a"
                font.family: root.appFont
                font.pixelSize: 15
            }

            MouseArea {
                id: wifiMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.LeftButton) {
                        root.toggleWifi()
                    } else {
                        Quickshell.execDetached(["kitty", "-e", "nmtui"])
                    }
                }
            }
        }

        // --- Battery ---
        Rectangle {
            Layout.fillWidth: true
            height: 58
            radius: root.cellRadius
            color: (batMouse.containsMouse || root.batteryOpen) ? root.cellHover : root.cellBg
            border.width: 1
            border.color: (batMouse.containsMouse || root.batteryOpen) ? "#a3be8c" : root.railBorder
            Behavior on color { ColorAnimation { duration: 100 } }

            Column {
                anchors.centerIn: parent
                spacing: 2

                Text {
                    text: UPower.displayDevice.state === UPowerDeviceState.Charging ? "󰂄" : "󰁹"
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#a3be8c"
                    font.family: root.appFont
                    font.pixelSize: 14
                }
                Text {
                    text: Math.round(UPower.displayDevice.percentage * 100)
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "#a3be8c"
                    font.family: root.appFont
                    font.pixelSize: 13
                    font.bold: true
                }
            }

            MouseArea {
                id: batMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleBattery()
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updateClock()
    }
}
