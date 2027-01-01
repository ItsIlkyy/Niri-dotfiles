import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Io

Scope {
    id: lockRoot

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool locked: false
    property bool startLocked: false
    property bool isClosing: false
    property string passwordText: ""
    property string statusMessage: ""
    property bool authenticating: false
    property bool keepScreenOn: false

    property real canvasOpacity: 0.0
    property real cardOpacity: 0.0
    property real cardScale: 0.94
    property real contentLift: 0

    property int batteryPercent: -1
    property string batteryStatus: "Unknown"

    // Power actions (bottom-left)
    readonly property var powerOptions: [
        { id: "suspend",  name: "Suspend",   icon: "󰤄", accent: "#88c0d0", cmd: ["systemctl", "suspend"] },
        { id: "reboot",   name: "Reboot",    icon: "󰜉", accent: "#ebcb8b", cmd: ["systemctl", "reboot"] },
        { id: "poweroff", name: "Power Off", icon: "󰐥", accent: "#bf616a", cmd: ["systemctl", "poweroff"] }
    ]
    property string pendingPowerId: ""

    readonly property int idleLockSeconds: 40
    readonly property int idleDpmsSeconds: 60
    readonly property int idleSuspendSeconds: 180 
    property bool monitorsOff: false

    Component.onCompleted: {
        if (startLocked) {
            lock()
        }
    }

    function toggleKeepScreenOn() {
        keepScreenOn = !keepScreenOn
    }

    function triggerPowerAction(opt) {
        if (!opt) return
        if (pendingPowerId !== opt.id) {
            pendingPowerId = opt.id
            confirmResetTimer.restart()
            return
        }
        confirmResetTimer.stop()
        pendingPowerId = ""
        Quickshell.execDetached(opt.cmd)
    }

    function batteryIcon() {
        if (batteryStatus === "Charging" || batteryStatus === "Full") return "󰂄"
        if (batteryPercent >= 90) return "󰁹"
        if (batteryPercent >= 70) return "󰂀"
        if (batteryPercent >= 50) return "󰁾"
        if (batteryPercent >= 30) return "󰁼"
        if (batteryPercent >= 15) return "󰁺"
        return "󰂃"
    }

    function batteryColor() {
        if (batteryStatus === "Charging" || batteryStatus === "Full") return "#a3be8c"
        if (batteryPercent <= 20 && batteryPercent >= 0) return "#bf616a"
        if (batteryPercent <= 40 && batteryPercent >= 0) return "#ebcb8b"
        return "#88c0d0"
    }

    function lock() {
        if (locked && !isClosing) return
        exitAnim.stop()
        unlockFailsafe.stop()
        confirmResetTimer.stop()
        pendingPowerId = ""
        isClosing = false
        passwordText = ""
        statusMessage = ""
        authenticating = false
        canvasOpacity = 0.0
        cardOpacity = 0.0
        cardScale = 0.94
        contentLift = 12
        locked = true
        enterAnim.restart()
        battProc.running = false
        battProc.running = true
    }

    function finishUnlock() {
        exitAnim.stop()
        unlockFailsafe.stop()
        confirmResetTimer.stop()
        pendingPowerId = ""
        locked = false
        isClosing = false
        passwordText = ""
        statusMessage = ""
        authenticating = false
        contentLift = 0
        wakeMonitors()
    }

    function unlock() {
        if (!locked) return
        if (isClosing) {
            finishUnlock()
            return
        }
        isClosing = true
        statusMessage = ""
        exitAnim.restart()
        unlockFailsafe.restart()
    }

    function toggle() {
        if (locked) unlock()
        else lock()
    }

    function powerOffMonitors() {
        if (!locked || monitorsOff) return
        monitorsOff = true
        Quickshell.execDetached(["niri", "msg", "action", "power-off-monitors"])
    }

    function wakeMonitors() {
        if (!monitorsOff) return
        monitorsOff = false
        Quickshell.execDetached(["niri", "msg", "action", "power-on-monitors"])
    }

    function suspendSystem() {
        Quickshell.execDetached(["systemctl", "suspend"])
    }

    function submitPassword() {
        if (authenticating || isClosing || passwordText.length === 0) return
        pendingPowerId = ""
        authenticating = true
        statusMessage = "Authenticating..."
        pam.start()
    }

    Timer {
        id: confirmResetTimer
        interval: 3000
        repeat: false
        onTriggered: lockRoot.pendingPowerId = ""
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: lockRoot; property: "canvasOpacity"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: lockRoot; property: "cardOpacity"; from: 0.0; to: 1.0; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation { target: lockRoot; property: "cardScale"; from: 0.94; to: 1.0; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.05 }
        NumberAnimation { target: lockRoot; property: "contentLift"; to: 0; duration: 320; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: lockRoot; property: "canvasOpacity"; to: 0.0; duration: 180; easing.type: Easing.InCubic }
        NumberAnimation { target: lockRoot; property: "cardOpacity"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
        NumberAnimation { target: lockRoot; property: "cardScale"; to: 0.95; duration: 180; easing.type: Easing.InCubic }
        NumberAnimation { target: lockRoot; property: "contentLift"; to: 10; duration: 160; easing.type: Easing.InCubic }
        onFinished: lockRoot.finishUnlock()
    }

    Timer {
        id: unlockFailsafe
        interval: 260
        repeat: false
        onTriggered: lockRoot.finishUnlock()
    }

    IpcHandler {
        target: "lockscreen"
        function lock() { lockRoot.lock() }
        function unlock() { lockRoot.unlock() }
        function toggle() { lockRoot.toggle() }
    }

    // Auto-lock on laptop lid close or system sleep via systemd-logind D-Bus signals
    Process {
        id: lidMonitor
        running: true
        command: [
            "sh", "-c",
            "gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1 | " +
            "awk '/PrepareForSleep.*true/ || /LidClosed.*true/ { print \"LOCK\"; fflush(); }'"
        ]
        stdout: SplitParser {
            onRead: data => {
                if (data.trim() === "LOCK") {
                    lockRoot.lock()
                }
            }
        }
    }

    Process {
        id: battProc
        running: true
        command: [
            "sh", "-c",
            "bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n 1); " +
            "if [ -n \"$bat\" ]; then " +
            "  printf '%s:%s' \"$(cat \"$bat/capacity\" 2>/dev/null || echo -1)\" \"$(cat \"$bat/status\" 2>/dev/null || echo Unknown)\"; " +
            "else " +
            "  printf -- '-1:None'; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.trim().split(":")
                if (parts.length >= 2) {
                    let pct = parseInt(parts[0])
                    lockRoot.batteryPercent = isNaN(pct) ? -1 : pct
                    lockRoot.batteryStatus = parts[1]
                }
            }
        }
    }

    Timer {
        interval: 15000
        running: lockRoot.locked
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            battProc.running = false
            battProc.running = true
        }
    }

    PamContext {
        id: pam
        config: "quickshell"
        user: Quickshell.env("USER")

        onPamMessage: {
            if (responseRequired) {
                respond(lockRoot.passwordText)
            }
        }

        onCompleted: result => {
            lockRoot.authenticating = false
            if (result === PamResult.Success) {
                Quickshell.execDetached([
                    "sh", "-c",
                    "printf '%s' \"$1\" | gnome-keyring-daemon --unlock --components=secrets >/dev/null 2>&1",
                    "--",
                    lockRoot.passwordText
                ])
                lockRoot.unlock()
            } else {
                lockRoot.passwordText = ""
                lockRoot.statusMessage = "Authentication failed"
            }
        }

        onError: error => {
            lockRoot.authenticating = false
            lockRoot.passwordText = ""
            lockRoot.statusMessage = "PAM error (" + error + ")"
        }
    }

    IdleMonitor {
        timeout: lockRoot.idleLockSeconds
        enabled: !lockRoot.keepScreenOn
        onIsIdleChanged: {
            if (isIdle && !lockRoot.keepScreenOn) {
                lockRoot.lock()
            }
        }
    }

    IdleMonitor {
        timeout: lockRoot.idleDpmsSeconds
        enabled: !lockRoot.keepScreenOn
        onIsIdleChanged: {
            if (isIdle && lockRoot.locked && !lockRoot.keepScreenOn) {
                lockRoot.powerOffMonitors()
            } else if (!isIdle) {
                lockRoot.wakeMonitors()
            }
        }
    }

    IdleMonitor {
        timeout: lockRoot.idleSuspendSeconds
        enabled: !lockRoot.keepScreenOn
        onIsIdleChanged: {
            if (isIdle && !lockRoot.keepScreenOn) {
                lockRoot.suspendSystem()
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: lockRoot.locked

        WlSessionLockSurface {
            id: lockSurface

            Rectangle {
                id: rootCanvas
                anchors.fill: parent
                color: "#242933"
                opacity: lockRoot.canvasOpacity

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#1b2029" }
                        GradientStop { position: 0.48; color: "#242a36" }
                        GradientStop { position: 1.0; color: "#171b22" }
                    }
                }

                // Soft ambient glow blobs (non-interactive)
                Rectangle {
                    width: 620
                    height: 620
                    radius: width / 2
                    x: (rootCanvas.width - width) / 2 - 30
                    y: rootCanvas.height * 0.30 - height / 2
                    color: "#1e88c0d0"
                    opacity: 0.8

                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 96
                        autoPaddingEnabled: true
                    }
                }

                Rectangle {
                    width: 520
                    height: 520
                    radius: width / 2
                    x: rootCanvas.width * 0.72 - width / 2
                    y: rootCanvas.height * 0.72 - height / 2
                    color: "#1c81a1c1"
                    opacity: 0.7

                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 96
                        autoPaddingEnabled: true
                    }
                }

                // Subtle edge vignette (non-interactive)
                Rectangle {
                    x: 0
                    y: 0
                    width: rootCanvas.width
                    height: 140
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#2e000000" }
                        GradientStop { position: 1.0; color: "#00000000" }
                    }
                }

                Rectangle {
                    x: 0
                    y: rootCanvas.height - height
                    width: rootCanvas.width
                    height: 140
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 1.0; color: "#2e000000" }
                    }
                }

                Rectangle {
                    x: 0
                    y: 0
                    width: 110
                    height: rootCanvas.height
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#2e000000" }
                        GradientStop { position: 1.0; color: "#00000000" }
                    }
                }

                Rectangle {
                    x: rootCanvas.width - width
                    y: 0
                    width: 110
                    height: rootCanvas.height
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 1.0; color: "#2e000000" }
                    }
                }

                FocusScope {
                    id: lockFocus
                    anchors.fill: parent
                    focus: true

                    Component.onCompleted: forceActiveFocus()

                    Keys.onPressed: event => {
                        if (lockRoot.monitorsOff) {
                            lockRoot.wakeMonitors()
                        }

                        if (lockRoot.authenticating || lockRoot.isClosing) {
                            event.accepted = true
                            return
                        }

                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            lockRoot.submitPassword()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Backspace) {
                            if (event.modifiers & Qt.ControlModifier) {
                                lockRoot.passwordText = ""
                            } else if (lockRoot.passwordText.length > 0) {
                                lockRoot.passwordText = lockRoot.passwordText.slice(0, -1)
                            }
                            lockRoot.statusMessage = ""
                            event.accepted = true
                        } else if (event.key === Qt.Key_Escape) {
                            lockRoot.passwordText = ""
                            lockRoot.statusMessage = ""
                            lockRoot.pendingPowerId = ""
                            event.accepted = true
                        } else if (event.text && event.text.length > 0 && !(event.modifiers & Qt.ControlModifier) && !(event.modifiers & Qt.AltModifier)) {
                            if (event.text.charCodeAt(0) >= 32) {
                                lockRoot.passwordText += event.text
                                lockRoot.statusMessage = ""
                                lockRoot.pendingPowerId = ""
                            }
                            event.accepted = true
                        }
                    }
                }

                Item {
                    id: hudBar
                    anchors.fill: parent
                    anchors.margins: 24
                    opacity: lockRoot.cardOpacity

                    // Top-Right Battery Pill
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        visible: lockRoot.batteryPercent >= 0
                        height: 36
                        width: battRow.implicitWidth + 22
                        radius: 12
                        color: "transparent"
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#343c4a" }
                            GradientStop { position: 1.0; color: "#2a313d" }
                        }
                        border.width: 1
                        border.color: "#434c5e"

                        CardShadow { radius: 12; blur: 16; offsetY: 5; color: "#99000000"; bleedTop: 18; bleedRight: 20; bleedBottom: 22; bleedLeft: 20 }

                        Row {
                            id: battRow
                            anchors.centerIn: parent
                            spacing: 7

                            Text {
                                text: lockRoot.batteryIcon()
                                color: lockRoot.batteryColor()
                                font.family: lockRoot.appFont
                                font.pixelSize: 14
                            }

                            Text {
                                text: lockRoot.batteryPercent + "%"
                                color: "#eceff4"
                                font.family: lockRoot.appFont
                                font.pixelSize: 12
                                font.bold: true
                            }

                            Item {
                                width: 34
                                height: 14

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 5
                                    radius: 2.5
                                    color: "#3b4252"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: parent.height
                                        radius: parent.radius
                                        width: parent.width * Math.max(0, Math.min(100, lockRoot.batteryPercent)) / 100
                                        color: lockRoot.batteryColor()
                                    }
                                }
                            }
                        }
                    }

                    // Bottom-Left Power Actions (Suspend / Reboot / Power Off)
                    Row {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        spacing: 8

                        Repeater {
                            model: lockRoot.powerOptions

                            Rectangle {
                                readonly property bool isConfirming: lockRoot.pendingPowerId === modelData.id
                                height: 36
                                width: pwrRow.implicitWidth + 22
                                radius: 12
                                color: isConfirming ? modelData.accent : (pwrMouse.containsMouse ? "#3b4252" : "#2e3440")
                                border.width: isConfirming ? 1.5 : 1
                                border.color: (isConfirming || pwrMouse.containsMouse) ? modelData.accent : "#434c5e"

                                Behavior on color { ColorAnimation { duration: 140 } }
                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                CardShadow { radius: 12; blur: 16; offsetY: 5; color: "#99000000"; bleedTop: 18; bleedRight: 20; bleedBottom: 22; bleedLeft: 20 }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    radius: Math.max(0, parent.radius - 1)
                                    color: "transparent"
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "#1affffff" }
                                        GradientStop { position: 0.5; color: "#00000000" }
                                        GradientStop { position: 1.0; color: "#14000000" }
                                    }
                                }

                                Row {
                                    id: pwrRow
                                    anchors.centerIn: parent
                                    spacing: 7

                                    Text {
                                        text: modelData.icon
                                        color: isConfirming ? "#242933" : modelData.accent
                                        font.family: lockRoot.appFont
                                        font.pixelSize: 14
                                    }

                                    Text {
                                        text: isConfirming ? ("Confirm " + modelData.name + "?") : modelData.name
                                        color: isConfirming ? "#242933" : "#eceff4"
                                        font.family: lockRoot.appFont
                                        font.pixelSize: 12
                                        font.bold: isConfirming
                                    }
                                }

                                MouseArea {
                                    id: pwrMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        lockRoot.triggerPowerAction(modelData)
                                        lockFocus.forceActiveFocus()
                                    }
                                }
                            }
                        }
                    }
                }

                // Center Clock & Password Card
                ColumnLayout {
                    id: centerBox
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: lockRoot.contentLift
                    spacing: 18
                    opacity: lockRoot.cardOpacity
                    scale: lockRoot.cardScale

                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 6

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 58
                            height: 58
                            radius: 29
                            color: "transparent"
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#3d4656" }
                                GradientStop { position: 1.0; color: "#2f3644" }
                            }
                            border.width: 1
                            border.color: "#4c566a"

                            CardShadow { radius: 29; blur: 20; offsetY: 7; color: "#99000000"; bleedTop: 24; bleedRight: 24; bleedBottom: 28; bleedLeft: 24 }

                            Text {
                                anchors.centerIn: parent
                                text: (Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                                color: "#88c0d0"
                                font.family: lockRoot.appFont
                                font.pixelSize: 24
                                font.bold: true
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Quickshell.env("USER") || ""
                            color: "#d8dee9"
                            font.family: lockRoot.appFont
                            font.pixelSize: 14
                            font.bold: true
                            font.letterSpacing: 0.5
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 4

                        Text {
                            id: clockText
                            Layout.alignment: Qt.AlignHCenter
                            color: "#eceff4"
                            font.family: lockRoot.appFont
                            font.pixelSize: 76
                            font.bold: true
                            font.letterSpacing: 1.5
                            text: Qt.formatTime(new Date(), "HH:mm")

                            layer.enabled: true
                            layer.effect: MultiEffect {
                                shadowEnabled: true
                                shadowBlur: 0.8
                                shadowColor: "#73000000"
                                shadowVerticalOffset: 5
                                autoPaddingEnabled: true
                            }
                        }

                        Text {
                            id: dateText
                            Layout.alignment: Qt.AlignHCenter
                            color: "#88c0d0"
                            font.family: lockRoot.appFont
                            font.pixelSize: 15
                            font.letterSpacing: 1.2
                            text: Qt.formatDate(new Date(), "dddd, d MMMM yyyy")
                        }

                        Timer {
                            interval: 1000
                            running: lockRoot.locked
                            repeat: true
                            triggeredOnStart: true
                            onTriggered: {
                                let now = new Date()
                                clockText.text = Qt.formatTime(now, "HH:mm")
                                dateText.text = Qt.formatDate(now, "dddd, d MMMM yyyy")
                            }
                        }
                    }

                    Rectangle {
                        id: passCard
                        Layout.alignment: Qt.AlignHCenter
                        width: 340
                        height: 52
                        radius: 16
                        color: "transparent"
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#353d4b" }
                            GradientStop { position: 1.0; color: "#2a313d" }
                        }
                        border.width: 1.5
                        border.color: {
                            if (lockRoot.authenticating) return "#ebcb8b"
                            if (lockRoot.statusMessage !== "") return "#bf616a"
                            if (lockRoot.passwordText.length > 0) return "#88c0d0"
                            return "#434c5e"
                        }
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        CardShadow { radius: 16; blur: 28; offsetY: 10; color: "#a6000000"; bleedTop: 38; bleedRight: 38; bleedBottom: 40; bleedLeft: 38 }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -2
                            radius: 18
                            color: "transparent"
                            border.width: 1
                            border.color: "#4088c0d0"
                            opacity: lockRoot.passwordText.length > 0 ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        Connections {
                            target: lockRoot
                            function onStatusMessageChanged() {
                                if (lockRoot.statusMessage.indexOf("failed") !== -1 || lockRoot.statusMessage.indexOf("error") !== -1) {
                                    shakeAnim.restart()
                                }
                            }
                        }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: passCard; property: "x"; from: passCard.x - 10; to: passCard.x + 10; duration: 45 }
                            NumberAnimation { target: passCard; property: "x"; from: passCard.x + 10; to: passCard.x - 8; duration: 45 }
                            NumberAnimation { target: passCard; property: "x"; from: passCard.x - 8; to: passCard.x + 6; duration: 45 }
                            NumberAnimation { target: passCard; property: "x"; to: passCard.x; duration: 45 }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 10

                            Text {
                                text: lockRoot.authenticating ? "󰌾" : "󰌿"
                                color: lockRoot.authenticating ? "#ebcb8b" : "#88c0d0"
                                font.family: lockRoot.appFont
                                font.pixelSize: 16
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Enter password..."
                                    color: "#7b88a1"
                                    font.family: lockRoot.appFont
                                    font.pixelSize: 13
                                    visible: lockRoot.passwordText.length === 0 && !lockRoot.authenticating
                                }

                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 7
                                    visible: lockRoot.passwordText.length > 0

                                    Repeater {
                                        model: Math.min(lockRoot.passwordText.length, 24)
                                        Rectangle {
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: "#eceff4"
                                            scale: 1.0

                                            NumberAnimation on scale {
                                                from: 0.2
                                                to: 1.0
                                                duration: 110
                                                easing.type: Easing.OutBack
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        height: 18
                        text: lockRoot.statusMessage
                        color: lockRoot.authenticating ? "#ebcb8b" : "#bf616a"
                        font.family: lockRoot.appFont
                        font.pixelSize: 12
                        opacity: text.length > 0 ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                    }
                }
            }
        }
    }
}
