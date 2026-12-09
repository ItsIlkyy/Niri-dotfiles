import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Io

FocusScope {
    id: root

    property string appFont: "FiraCode Nerd Font"
    property bool isActive: false
    property bool doNotDisturb: false
    signal toggleDnd()
    signal requestClose()

    property string uptimeStr: "..."
    property int brightPercent: 50
    property bool wifiOn: true
    property bool btOn: false
    property int pendingPowerIdx: -1 // 11: Suspend, 12: Reboot, 13: Power Off

    // Keyboard focus map:
    // 0: Prev | 1: Play/Pause | 2: Next
    // 3: Volume Slider | 4: Brightness Slider
    // 5: Wi-Fi | 6: Bluetooth | 7: DND
    // 8: Wallpapers | 9: Screenshot | 10: Lock
    // 11: Suspend | 12: Reboot | 13: Power Off
    property int focusIdx: 5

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
            root.wifiOn = !root.wifiOn
            Quickshell.execDetached(["nmcli", "radio", "wifi", root.wifiOn ? "on" : "off"])
        } else if (focusIdx === 6) {
            root.clearPendingPower()
            root.btOn = !root.btOn
            Quickshell.execDetached(["bluetoothctl", "power", root.btOn ? "on" : "off"])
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

    function moveLeft() {
        if (focusIdx === 3) { adjustVolume(-0.05); return }
        if (focusIdx === 4) { adjustBrightness(-5); return }
        if (focusIdx === 1) focusIdx = 0
        else if (focusIdx === 2) focusIdx = 1
        else if (focusIdx >= 6 && focusIdx <= 7) focusIdx -= 1
        else if (focusIdx >= 9 && focusIdx <= 10) focusIdx -= 1
        else if (focusIdx >= 12 && focusIdx <= 13) focusIdx -= 1
    }

    function moveRight() {
        if (focusIdx === 3) { adjustVolume(0.05); return }
        if (focusIdx === 4) { adjustBrightness(5); return }
        if (focusIdx === 0) focusIdx = 1
        else if (focusIdx === 1) focusIdx = 2
        else if (focusIdx >= 5 && focusIdx <= 6) focusIdx += 1
        else if (focusIdx >= 8 && focusIdx <= 9) focusIdx += 1
        else if (focusIdx >= 11 && focusIdx <= 12) focusIdx += 1
    }

    function moveUp() {
        if (focusIdx === 3) focusIdx = 1
        else if (focusIdx === 4) focusIdx = 3
        else if (focusIdx >= 5 && focusIdx <= 7) focusIdx = 4
        else if (focusIdx >= 8 && focusIdx <= 13) focusIdx -= 3
    }

    function moveDown() {
        if (focusIdx <= 2) focusIdx = 3
        else if (focusIdx === 3) focusIdx = 4
        else if (focusIdx === 4) focusIdx = 5
        else if (focusIdx >= 5 && focusIdx <= 10) focusIdx += 3
    }

    Keys.onPressed: event => {
        if (event.modifiers & Qt.AltModifier) return
        if (event.key === Qt.Key_Escape && root.pendingPowerIdx !== -1) {
            root.clearPendingPower()
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
            moveLeft(); event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
            moveRight(); event.accepted = true
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            moveUp(); event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            moveDown(); event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            activateFocused(); event.accepted = true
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
            "wifi=$(nmcli radio wifi 2>/dev/null || echo enabled); " +
            "bt=$(bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && echo 1 || echo 0); " +
            "printf '%s|%s|%s|%s\\n' \"$up\" \"$bri\" \"$wifi\" \"$bt\""
        ]
        stdout: SplitParser {
            onRead: data => {
                let p = data.trim().split("|")
                if (p.length >= 4) {
                    if (p[0]) root.uptimeStr = p[0]
                    let b = parseInt(p[1])
                    if (!isNaN(b)) root.brightPercent = b
                    root.wifiOn = (p[2] === "enabled")
                    root.btOn = (p[3] === "1")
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
        // 1. TOP ROW: SYSTEM INFO & MEDIA
        // =========================================================
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 144
            Layout.maximumHeight: 144
            spacing: 10

            // System Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: "#2e3440"
                border.width: 1
                border.color: "#434c5e"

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
                            color: "#242933"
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
                                color: "#8f9bb3"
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
                        color: "#242933"
                        border.width: 1
                        border.color: "#3b4252"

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
                                color: "#d8dee9"
                                font.family: root.appFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // Media Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: "#2e3440"
                border.width: 1
                border.color: "#434c5e"

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    Rectangle {
                        width: 112
                        height: 112
                        radius: 10
                        color: "#242933"
                        border.width: 1
                        border.color: "#3b4252"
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
                            color: "#81a1c1"
                            font.family: root.appFont
                            font.pixelSize: 28
                            visible: !root.activePlayer || !root.activePlayer.trackArtUrl
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 3

                        Text {
                            Layout.fillWidth: true
                            text: root.activePlayer?.trackTitle || "No Media Playing"
                            color: "#eceff4"
                            font.family: root.appFont
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.activePlayer?.trackArtist || "Start Spotify, mpv, or browser"
                            color: "#8f9bb3"
                            font.family: root.appFont
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Item { Layout.fillHeight: true }

                        Row {
                            spacing: 8

                            Rectangle {
                                width: 34; height: 32; radius: 8
                                color: (prevM.containsMouse || root.focusIdx === 0) ? "#3b4252" : "#242933"
                                border.width: root.focusIdx === 0 ? 1.5 : 1
                                border.color: root.focusIdx === 0 ? "#88c0d0" : "#3b4252"
                                opacity: root.activePlayer ? 1.0 : 0.45

                                Text {
                                    anchors.centerIn: parent; text: "󰒮"; color: "#88c0d0"
                                    font.family: root.appFont; font.pixelSize: 14
                                }
                                MouseArea {
                                    id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.focusIdx = 0; root.activateFocused() }
                                }
                            }

                            Rectangle {
                                width: 42; height: 32; radius: 8
                                color: (playM.containsMouse || root.focusIdx === 1) ? "#88c0d0" : "#81a1c1"
                                border.width: root.focusIdx === 1 ? 1.5 : 0
                                border.color: "#eceff4"
                                opacity: root.activePlayer ? 1.0 : 0.45

                                Text {
                                    anchors.centerIn: parent
                                    text: (root.activePlayer?.playbackState === MprisPlaybackState.Playing) ? "󰏤" : "󰐊"
                                    color: "#242933"; font.family: root.appFont; font.pixelSize: 16
                                }
                                MouseArea {
                                    id: playM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.focusIdx = 1; root.activateFocused() }
                                }
                            }

                            Rectangle {
                                width: 34; height: 32; radius: 8
                                color: (nextM.containsMouse || root.focusIdx === 2) ? "#3b4252" : "#242933"
                                border.width: root.focusIdx === 2 ? 1.5 : 1
                                border.color: root.focusIdx === 2 ? "#88c0d0" : "#3b4252"
                                opacity: root.activePlayer ? 1.0 : 0.45

                                Text {
                                    anchors.centerIn: parent; text: "󰒭"; color: "#81a1c1"
                                    font.family: root.appFont; font.pixelSize: 14
                                }
                                MouseArea {
                                    id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.focusIdx = 2; root.activateFocused() }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =========================================================
        // 2. AUDIO & DISPLAY SLIDERS
        // =========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 82
            Layout.maximumHeight: 82
            radius: 12
            color: "#2e3440"
            border.width: (root.focusIdx === 3 || root.focusIdx === 4) ? 1.5 : 1
            border.color: (root.focusIdx === 3 || root.focusIdx === 4) ? "#88c0d0" : "#434c5e"

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                spacing: 8

                // Volume
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: root.volMuted ? "󰝟" : "󰕾"
                        color: root.volMuted ? "#bf616a" : "#88c0d0"
                        font.family: root.appFont; font.pixelSize: 15
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.focusIdx = 3
                                if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                            }
                        }
                    }

                    Text {
                        text: "Volume"
                        color: "#d8dee9"
                        font.family: root.appFont; font.pixelSize: 11
                        Layout.preferredWidth: 74
                    }

                    Item {
                        id: volBar
                        Layout.fillWidth: true
                        height: 16

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: root.focusIdx === 3 ? 8 : 6; radius: 4
                            color: "#242933"
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(6, volBar.width * Math.min(1.0, root.volPercent / 100.0))
                            height: root.focusIdx === 3 ? 8 : 6; radius: 4
                            color: root.volMuted ? "#bf616a" : "#88c0d0"
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => { root.focusIdx = 3; updateVol(mouse.x) }
                            onPositionChanged: mouse => { if (pressed) updateVol(mouse.x) }
                            function updateVol(mx) {
                                if (!root.sink?.audio) return
                                root.sink.audio.volume = Math.max(0.0, Math.min(1.0, mx / volBar.width))
                            }
                        }
                    }

                    Text {
                        Layout.preferredWidth: 38
                        horizontalAlignment: Text.AlignRight
                        text: root.volPercent + "%"
                        color: "#eceff4"; font.family: root.appFont; font.pixelSize: 11; font.bold: true
                    }
                }

                // Brightness
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "󰃠"
                        color: "#ebcb8b"
                        font.family: root.appFont; font.pixelSize: 15
                    }

                    Text {
                        text: "Brightness"
                        color: "#d8dee9"
                        font.family: root.appFont; font.pixelSize: 11
                        Layout.preferredWidth: 74
                    }

                    Item {
                        id: briBar
                        Layout.fillWidth: true
                        height: 16

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: root.focusIdx === 4 ? 8 : 6; radius: 4
                            color: "#242933"
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(6, briBar.width * Math.min(1.0, root.brightPercent / 100.0))
                            height: root.focusIdx === 4 ? 8 : 6; radius: 4
                            color: "#ebcb8b"
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => { root.focusIdx = 4; updateBri(mouse.x) }
                            onPositionChanged: mouse => { if (pressed) updateBri(mouse.x) }
                            function updateBri(mx) {
                                let pct = Math.round(Math.max(5, Math.min(100, (mx / briBar.width) * 100)))
                                root.brightPercent = pct
                                Quickshell.execDetached(["brightnessctl", "set", pct + "%"])
                            }
                        }
                    }

                    Text {
                        Layout.preferredWidth: 38
                        horizontalAlignment: Text.AlignRight
                        text: root.brightPercent + "%"
                        color: "#eceff4"; font.family: root.appFont; font.pixelSize: 11; font.bold: true
                    }
                }
            }
        }

        // =========================================================
        // 3. QUICK TOGGLES (3x2 Cards: Indices 5..10)
        // =========================================================
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 3
            rowSpacing: 10
            columnSpacing: 10

            // 5. Wi-Fi
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12
                color: "#2e3440"
                border.width: root.focusIdx === 5 ? 1.5 : 1
                border.color: root.focusIdx === 5 ? "#88c0d0" : (root.wifiOn ? "#4c566a" : "#3b4252")

                RowLayout {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Rectangle {
                        width: 34; height: 34; radius: 9; color: "#242933"
                        Text {
                            anchors.centerIn: parent
                            text: root.wifiOn ? "󰤨" : "󰤭"
                            color: root.wifiOn ? "#88c0d0" : "#bf616a"
                            font.family: root.appFont; font.pixelSize: 16
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Wi-Fi"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true }
                        Text {
                            text: root.wifiOn ? "On" : "Off"
                            color: root.wifiOn ? "#88c0d0" : "#8f9bb3"
                            font.family: root.appFont; font.pixelSize: 10
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 5; root.activateFocused() }
                }
            }

            // 6. Bluetooth
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12
                color: "#2e3440"
                border.width: root.focusIdx === 6 ? 1.5 : 1
                border.color: root.focusIdx === 6 ? "#81a1c1" : (root.btOn ? "#4c566a" : "#3b4252")

                RowLayout {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Rectangle {
                        width: 34; height: 34; radius: 9; color: "#242933"
                        Text {
                            anchors.centerIn: parent
                            text: root.btOn ? "󰂯" : "󰂲"
                            color: root.btOn ? "#81a1c1" : "#8f9bb3"
                            font.family: root.appFont; font.pixelSize: 16
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Bluetooth"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true }
                        Text {
                            text: root.btOn ? "On" : "Off"
                            color: root.btOn ? "#81a1c1" : "#8f9bb3"
                            font.family: root.appFont; font.pixelSize: 10
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 6; root.activateFocused() }
                }
            }

            // 7. Do Not Disturb
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12
                color: "#2e3440"
                border.width: root.focusIdx === 7 ? 1.5 : 1
                border.color: root.focusIdx === 7 ? "#ebcb8b" : (root.doNotDisturb ? "#4c566a" : "#3b4252")

                RowLayout {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Rectangle {
                        width: 34; height: 34; radius: 9; color: "#242933"
                        Text {
                            anchors.centerIn: parent
                            text: root.doNotDisturb ? "󰂛" : "󰂚"
                            color: root.doNotDisturb ? "#ebcb8b" : "#8f9bb3"
                            font.family: root.appFont; font.pixelSize: 16
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Do Not Disturb"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true }
                        Text {
                            text: root.doNotDisturb ? "Enabled" : "Disabled"
                            color: root.doNotDisturb ? "#ebcb8b" : "#8f9bb3"
                            font.family: root.appFont; font.pixelSize: 10
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 7; root.activateFocused() }
                }
            }

            // 8. Wallpaper
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12
                color: (wallM.containsMouse || root.focusIdx === 8) ? "#3b4252" : "#2e3440"
                border.width: root.focusIdx === 8 ? 1.5 : 1
                border.color: root.focusIdx === 8 ? "#a3be8c" : "#3b4252"

                RowLayout {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Rectangle {
                        width: 34; height: 34; radius: 9; color: "#242933"
                        Text {
                            anchors.centerIn: parent; text: "󰸉"; color: "#a3be8c"
                            font.family: root.appFont; font.pixelSize: 16
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Wallpapers"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true }
                        Text { text: "Change background"; color: "#8f9bb3"; font.family: root.appFont; font.pixelSize: 10 }
                    }
                }
                MouseArea {
                    id: wallM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 8; root.activateFocused() }
                }
            }

            // 9. Screenshot
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12
                color: (ssM.containsMouse || root.focusIdx === 9) ? "#3b4252" : "#2e3440"
                border.width: root.focusIdx === 9 ? 1.5 : 1
                border.color: root.focusIdx === 9 ? "#88c0d0" : "#3b4252"

                RowLayout {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Rectangle {
                        width: 34; height: 34; radius: 9; color: "#242933"
                        Text {
                            anchors.centerIn: parent; text: "󰄀"; color: "#88c0d0"
                            font.family: root.appFont; font.pixelSize: 16
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Screenshot"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true }
                        Text { text: "Capture screen"; color: "#8f9bb3"; font.family: root.appFont; font.pixelSize: 10 }
                    }
                }
                MouseArea {
                    id: ssM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 9; root.activateFocused() }
                }
            }

            // 10. Lock
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                radius: 12
                color: (lockM.containsMouse || root.focusIdx === 10) ? "#3b4252" : "#2e3440"
                border.width: root.focusIdx === 10 ? 1.5 : 1
                border.color: root.focusIdx === 10 ? "#a3be8c" : "#3b4252"

                RowLayout {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Rectangle {
                        width: 34; height: 34; radius: 9; color: "#242933"
                        Text {
                            anchors.centerIn: parent; text: "󰌾"; color: "#a3be8c"
                            font.family: root.appFont; font.pixelSize: 16
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Lock"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 12; font.bold: true }
                        Text { text: "Lock screen"; color: "#8f9bb3"; font.family: root.appFont; font.pixelSize: 10 }
                    }
                }
                MouseArea {
                    id: lockM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.focusIdx = 10; root.activateFocused() }
                }
            }
        }

        // =========================================================
        // 4. LOCKSCREEN-STYLE POWER PILLS (Indices 11..13)
        // =========================================================
        Row {
            Layout.alignment: Qt.AlignRight
            spacing: 8

            // 11. Suspend
            Rectangle {
                readonly property bool isConfirming: root.pendingPowerIdx === 11
                readonly property bool isFocused: root.focusIdx === 11 || susM.containsMouse
                height: 34
                width: susRow.implicitWidth + 22
                radius: 11
                color: isConfirming ? "#88c0d0" : (isFocused ? "#3b4252" : "#2e3440")
                border.width: isConfirming ? 1.5 : 1
                border.color: (isConfirming || isFocused) ? "#88c0d0" : "#3b4252"

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Row {
                    id: susRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰤄"
                        color: isConfirming ? "#242933" : "#88c0d0"
                        font.family: root.appFont
                        font.pixelSize: 14
                    }

                    Text {
                        text: isConfirming ? "Confirm Suspend?" : "Suspend"
                        color: isConfirming ? "#242933" : "#eceff4"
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
                readonly property bool isConfirming: root.pendingPowerIdx === 12
                readonly property bool isFocused: root.focusIdx === 12 || rebM.containsMouse
                height: 34
                width: rebRow.implicitWidth + 22
                radius: 11
                color: isConfirming ? "#ebcb8b" : (isFocused ? "#3b4252" : "#2e3440")
                border.width: isConfirming ? 1.5 : 1
                border.color: (isConfirming || isFocused) ? "#ebcb8b" : "#3b4252"

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Row {
                    id: rebRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰜉"
                        color: isConfirming ? "#242933" : "#ebcb8b"
                        font.family: root.appFont
                        font.pixelSize: 14
                    }

                    Text {
                        text: isConfirming ? "Confirm Reboot?" : "Reboot"
                        color: isConfirming ? "#242933" : "#eceff4"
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
                readonly property bool isConfirming: root.pendingPowerIdx === 13
                readonly property bool isFocused: root.focusIdx === 13 || offM.containsMouse
                height: 34
                width: offRow.implicitWidth + 22
                radius: 11
                color: isConfirming ? "#bf616a" : (isFocused ? "#3b4252" : "#2e3440")
                border.width: isConfirming ? 1.5 : 1
                border.color: (isConfirming || isFocused) ? "#bf616a" : "#3b4252"

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Row {
                    id: offRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: "󰐥"
                        color: isConfirming ? "#242933" : "#bf616a"
                        font.family: root.appFont
                        font.pixelSize: 14
                    }

                    Text {
                        text: isConfirming ? "Confirm Power Off?" : "Power Off"
                        color: isConfirming ? "#242933" : "#eceff4"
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
