import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: wifiWindow

    property string appFont: "FiraCode Nerd Font"
    property bool isOpen: false
    property bool wifiEnabled: true
    property bool scanning: false
    property int netCount: 0
    property int selectedIndex: 0

    property bool passwordMode: false
    property bool peekPassword: false
    property string pendingSsid: ""
    property string statusMessage: ""
    property bool pendingRescan: false
    property var savedPasswords: ({})

    readonly property string credsFile: (Quickshell.env("HOME") || "/home/" + (Quickshell.env("USER") || "zb")) + "/.config/quickshell/state/wifi_passwords.json"

    anchors {
        bottom: true
        left: true
    }
    margins {
        left: 10
        bottom: 10
    }
    implicitWidth: 420
    implicitHeight: 460
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    ListModel {
        id: wifiModel
    }

    function focusList() {
        passwordInput.focus = false
        rootScope.focus = true
        rootScope.forceActiveFocus()
    }

    function open() {
        if (isOpen) {
            focusList()
            loadSavedPasswords()
            triggerScan(false)
            return
        }
        passwordMode = false
        peekPassword = false
        passwordInput.text = ""
        statusMessage = ""
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        loadSavedPasswords()
        triggerScan(false)
        focusTimer.restart()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        startScanTimer.stop()
        focusTimer.stop()
        passwordMode = false
        peekPassword = false
        passwordInput.text = ""
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    function loadSavedPasswords() {
        credsProc.running = false
        credsProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"" + credsFile + "\")\" && touch \"" + credsFile + "\" && cat \"" + credsFile + "\""
        ]
        credsProc.running = true
    }

    function savePasswordForSsid(ssid, pass) {
        if (!ssid || !pass) return
        let copy = Object.assign({}, wifiWindow.savedPasswords)
        copy[ssid] = pass
        wifiWindow.savedPasswords = copy

        let jsonStr = JSON.stringify(copy, null, 2)
        // Base64 encode to avoid shell quoting issues
        let b64 = Qt.btoa(unescape(encodeURIComponent(jsonStr)))
        saveCredsProc.running = false
        saveCredsProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"" + credsFile + "\")\" && printf '%s' '" + b64 + "' | base64 -d > \"" + credsFile + "\" && chmod 600 \"" + credsFile + "\""
        ]
        saveCredsProc.running = true
    }

    function forgetPasswordForSsid(ssid) {
        if (!ssid || !wifiWindow.savedPasswords[ssid]) return
        let copy = Object.assign({}, wifiWindow.savedPasswords)
        delete copy[ssid]
        wifiWindow.savedPasswords = copy
        passwordInput.text = ""
        wifiWindow.statusMessage = "Forgot saved password for " + ssid

        let jsonStr = JSON.stringify(copy, null, 2)
        let b64 = Qt.btoa(unescape(encodeURIComponent(jsonStr)))
        saveCredsProc.running = false
        saveCredsProc.command = [
            "sh", "-c",
            "printf '%s' '" + b64 + "' | base64 -d > \"" + credsFile + "\" && chmod 600 \"" + credsFile + "\""
        ]
        saveCredsProc.running = true
    }

    function triggerScan(forceRescan) {
        wifiWindow.scanning = true
        wifiWindow.pendingRescan = forceRescan
        scanProc.running = false
        startScanTimer.restart()
    }

    function toggleRadio() {
        let nextOn = !wifiEnabled
        wifiEnabled = nextOn
        passwordMode = false
        peekPassword = false
        statusMessage = nextOn ? "Enabling Wi-Fi..." : "Disabling Wi-Fi..."
        actionProc.running = false
        actionProc.command = ["nmcli", "radio", "wifi", nextOn ? "on" : "off"]
        actionProc.running = true
        radioSyncTimer.restart()
    }

    function disconnectCurrent() {
        passwordMode = false
        peekPassword = false
        statusMessage = "Disconnecting Wi-Fi..."
        actionProc.running = false
        actionProc.command = [
            "sh", "-c",
            "dev=$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null | awk -F: '$2==\"wifi\" && $3==\"connected\"{print $1; exit}'); " +
            "if [ -n \"$dev\" ]; then nmcli dev disconnect \"$dev\"; else echo \"No active Wi-Fi connection\"; fi"
        ]
        actionProc.running = true
        refreshTimer.restart()
    }

    function activateNetworkAt(idx) {
        if (idx < 0 || idx >= wifiModel.count) return
        let net = wifiModel.get(idx)
        if (!net || !net.ssid) return
        if (net.active) {
            statusMessage = "Connected to " + net.ssid + " (d to disconnect)"
            return
        }
        let hasSecurity = net.security && net.security !== "--" && net.security !== ""
        let remembered = wifiWindow.savedPasswords[net.ssid] || ""

        if (hasSecurity) {
            pendingSsid = net.ssid
            peekPassword = false
            passwordInput.text = remembered
            passwordMode = true
            statusMessage = remembered
                ? "Saved password loaded for " + net.ssid + " (Enter to connect)"
                : "Password for " + net.ssid + " (Esc to cancel)"
            passwordFocusTimer.restart()
            return
        }
        connectToSsid(net.ssid, "")
    }

    function connectToSsid(ssid, pass) {
        passwordMode = false
        peekPassword = false
        if (pass && pass.length > 0) {
            savePasswordForSsid(ssid, pass)
        }
        statusMessage = "Connecting to " + ssid + "..."
        actionProc.running = false
        if (pass && pass.length > 0) {
            actionProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", pass]
        } else {
            actionProc.command = ["nmcli", "dev", "wifi", "connect", ssid]
        }
        actionProc.running = true
        focusTimer.restart()
        refreshTimer.restart()
    }

    Timer {
        id: focusTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (wifiWindow.isOpen && !wifiWindow.passwordMode) {
                wifiWindow.focusList()
            }
        }
    }

    Timer {
        id: passwordFocusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (wifiWindow.isOpen && wifiWindow.passwordMode) {
                rootScope.focus = false
                passwordInput.focus = true
                passwordInput.forceActiveFocus()
            }
        }
    }

    Timer {
        id: startScanTimer
        interval: 20
        repeat: false
        onTriggered: {
            let cmdStr = wifiWindow.pendingRescan
                ? "nmcli dev wifi rescan 2>/dev/null; nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list"
                : "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list"
            scanProc.command = ["sh", "-c", cmdStr]
            scanProc.running = true
        }
    }

    Timer {
        id: radioSyncTimer
        interval: 700
        repeat: false
        onTriggered: wifiWindow.triggerScan(true)
    }

    Timer {
        id: refreshTimer
        interval: 1400
        repeat: false
        onTriggered: wifiWindow.triggerScan(false)
    }

    Process {
        id: credsProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = text.trim()
                if (!raw) {
                    wifiWindow.savedPasswords = ({})
                    return
                }
                try {
                    let obj = JSON.parse(raw)
                    if (obj && typeof obj === "object") {
                        wifiWindow.savedPasswords = obj
                    }
                } catch (e) {
                    wifiWindow.savedPasswords = ({})
                }
            }
        }
    }

    Process {
        id: saveCredsProc
        running: false
    }

    Process {
        id: scanProc
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                wifiWindow.scanning = false
                wifiWindow.wifiEnabled = true

                let rawLines = text.split("\n")
                let dedup = {}
                let list = []

                for (let i = 0; i < rawLines.length; i++) {
                    let line = rawLines[i].trim()
                    if (!line) continue

                    let safe = line.replace(/\\:/g, "\u0001")
                    let parts = safe.split(":")
                    if (parts.length < 4) continue

                    let active = parts[0].indexOf("*") !== -1
                    let security = parts[parts.length - 1].replace(/\u0001/g, ":").trim()
                    let signal = parseInt(parts[parts.length - 2].trim()) || 0
                    let ssid = parts.slice(1, parts.length - 2).join(":").replace(/\u0001/g, ":").trim()

                    if (!ssid || ssid === "--") continue

                    if (dedup[ssid]) {
                        if (active) dedup[ssid].active = true
                        if (signal > dedup[ssid].signal) dedup[ssid].signal = signal
                        continue
                    }

                    let entry = {
                        active: active,
                        ssid: ssid,
                        signal: signal,
                        security: security,
                        saved: !!wifiWindow.savedPasswords[ssid]
                    }
                    dedup[ssid] = entry
                    list.push(entry)
                }

                list.sort((a, b) => {
                    if (a.active !== b.active) return a.active ? -1 : 1
                    return b.signal - a.signal
                })

                wifiModel.clear()
                for (let k = 0; k < list.length; k++) {
                    wifiModel.append(list[k])
                }
                wifiWindow.netCount = list.length

                if (list.length === 0) {
                    wifiWindow.selectedIndex = 0
                } else if (wifiWindow.selectedIndex >= list.length) {
                    wifiWindow.selectedIndex = list.length - 1
                }
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                let err = text.trim()
                if (err) {
                    wifiWindow.scanning = false
                    wifiWindow.statusMessage = err.split("\n")[0]
                }
            }
        }
    }

    Process {
        id: actionProc
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                if (out) wifiWindow.statusMessage = out.split("\n")[0]
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                let err = text.trim()
                if (err) wifiWindow.statusMessage = err.split("\n")[0]
            }
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 170; easing.type: Easing.OutBack; easing.overshoot: 1.04 }
        NumberAnimation { target: card; property: "x"; from: -12; to: 0; duration: 160; easing.type: Easing.OutCubic }
        onFinished: {
            if (!wifiWindow.passwordMode) wifiWindow.focusList()
        }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: card; property: "opacity"; to: 0.0; duration: 120; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "scale"; to: 0.96; duration: 120; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "x"; to: -12; duration: 120; easing.type: Easing.InCubic }
        onFinished: wifiWindow.isOpen = false
    }

    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (wifiWindow.passwordMode) {
                    wifiWindow.passwordMode = false
                    wifiWindow.peekPassword = false
                    passwordInput.text = ""
                    wifiWindow.statusMessage = "Cancelled"
                    wifiWindow.focusList()
                } else {
                    wifiWindow.close()
                }
                event.accepted = true
                return
            }

            if (wifiWindow.passwordMode) return
            if (event.modifiers & Qt.AltModifier) return

            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                if (wifiWindow.netCount > 0) {
                    wifiWindow.selectedIndex = Math.min(wifiWindow.netCount - 1, wifiWindow.selectedIndex + 1)
                    netList.positionViewAtIndex(wifiWindow.selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                if (wifiWindow.netCount > 0) {
                    wifiWindow.selectedIndex = Math.max(0, wifiWindow.selectedIndex - 1)
                    netList.positionViewAtIndex(wifiWindow.selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (wifiWindow.wifiEnabled && wifiWindow.netCount > 0) {
                    wifiWindow.activateNetworkAt(wifiWindow.selectedIndex)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_R) {
                wifiWindow.triggerScan(true)
                event.accepted = true
            } else if (event.key === Qt.Key_T) {
                wifiWindow.toggleRadio()
                event.accepted = true
            } else if (event.key === Qt.Key_D) {
                wifiWindow.disconnectCurrent()
                event.accepted = true
            }
        }

        Rectangle {
            id: card
            anchors.fill: parent
            radius: 16
            color: "#2e3440"
            border.width: 1
            border.color: "#434c5e"
            opacity: 0.0
            scale: 0.96
            transformOrigin: Item.Left

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    Layout.maximumHeight: 32
                    spacing: 10

                    Text {
                        text: wifiWindow.wifiEnabled ? "󰤨" : "󰤭"
                        color: wifiWindow.wifiEnabled ? "#88c0d0" : "#bf616a"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 20
                    }

                    Text {
                        text: "Wi-Fi Networks"
                        color: "#eceff4"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 17
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        height: 26
                        width: radioBadgeTxt.implicitWidth + 16
                        radius: 8
                        color: wifiWindow.wifiEnabled ? "#3b4252" : "#bf616a"
                        border.width: 1
                        border.color: wifiWindow.wifiEnabled ? "#88c0d0" : "#bf616a"

                        Text {
                            id: radioBadgeTxt
                            anchors.centerIn: parent
                            text: wifiWindow.wifiEnabled ? "On (t)" : "Off (t)"
                            color: wifiWindow.wifiEnabled ? "#88c0d0" : "#242933"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 11
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                wifiWindow.toggleRadio()
                                wifiWindow.focusList()
                            }
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 8
                        color: closeM.containsMouse ? "#bf616a" : "#3b4252"

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeM.containsMouse ? "#242933" : "#d8dee9"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                        MouseArea {
                            id: closeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: wifiWindow.close()
                        }
                    }
                }

                // Password bar with Peek button + Forget option
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    Layout.maximumHeight: 42
                    radius: 10
                    visible: wifiWindow.passwordMode
                    color: "#242933"
                    border.width: 2
                    border.color: "#88c0d0"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "󰌾"
                            color: "#ebcb8b"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 14
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Password for " + wifiWindow.pendingSsid + "..."
                                color: "#7b88a1"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 12
                                visible: passwordInput.text.length === 0
                            }

                            TextInput {
                                id: passwordInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: wifiWindow.peekPassword ? TextInput.Normal : TextInput.Password
                                color: "#eceff4"
                                selectionColor: "#5e81ac"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 12
                                clip: true

                                Keys.onReturnPressed: event => {
                                    wifiWindow.connectToSsid(wifiWindow.pendingSsid, passwordInput.text)
                                    event.accepted = true
                                }
                                Keys.onEscapePressed: event => {
                                    wifiWindow.passwordMode = false
                                    wifiWindow.peekPassword = false
                                    passwordInput.text = ""
                                    wifiWindow.statusMessage = "Cancelled"
                                    wifiWindow.focusList()
                                    event.accepted = true
                                }
                            }
                        }

                        // Peek button
                        Rectangle {
                            height: 26
                            width: peekTxt.implicitWidth + 12
                            radius: 7
                            color: wifiWindow.peekPassword ? "#88c0d0" : "#3b4252"

                            Text {
                                id: peekTxt
                                anchors.centerIn: parent
                                text: wifiWindow.peekPassword ? "󰈈 Hide" : "󰈉 Peek"
                                color: wifiWindow.peekPassword ? "#242933" : "#d8dee9"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    wifiWindow.peekPassword = !wifiWindow.peekPassword
                                    passwordInput.forceActiveFocus()
                                }
                            }
                        }

                        // Forget saved password button (if saved)
                        Rectangle {
                            visible: !!wifiWindow.savedPasswords[wifiWindow.pendingSsid]
                            height: 26
                            width: forgetTxt.implicitWidth + 10
                            radius: 7
                            color: "#3b4252"

                            Text {
                                id: forgetTxt
                                anchors.centerIn: parent
                                text: "Forget"
                                color: "#bf616a"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    wifiWindow.forgetPasswordForSsid(wifiWindow.pendingSsid)
                                    passwordInput.forceActiveFocus()
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    Layout.maximumHeight: 22
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: wifiWindow.scanning
                              ? "Scanning nearby networks..."
                              : (wifiWindow.statusMessage || "jk: move • Enter: connect • r: rescan • d: disconnect")
                        color: "#8f9bb3"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "Rescan (r)"
                        color: "#88c0d0"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 10
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                wifiWindow.triggerScan(true)
                                wifiWindow.focusList()
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        text: !wifiWindow.wifiEnabled
                              ? "Wi-Fi is turned off (press 't' to enable)"
                              : (wifiWindow.scanning ? "Searching..." : "No Wi-Fi networks found")
                        color: "#7b88a1"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 12
                        visible: !wifiWindow.wifiEnabled || wifiWindow.netCount === 0
                    }

                    ListView {
                        id: netList
                        anchors.fill: parent
                        clip: true
                        spacing: 8
                        model: wifiModel
                        visible: wifiWindow.wifiEnabled && wifiWindow.netCount > 0

                        delegate: Rectangle {
                            width: ListView.view.width
                            height: 50
                            radius: 11
                            readonly property bool isSel: index === wifiWindow.selectedIndex && !wifiWindow.passwordMode
                            readonly property bool isSaved: !!wifiWindow.savedPasswords[ssid]
                            color: isSel ? "#434c5e" : "#3b4252"
                            border.width: isSel ? 2 : 1
                            border.color: isSel ? "#88c0d0" : (active ? "#a3be8c" : "#4c566a")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Text {
                                    text: active ? "󰤨" : (signal >= 50 ? "󰤢" : "󰤟")
                                    color: active ? "#a3be8c" : "#88c0d0"
                                    font.family: wifiWindow.appFont
                                    font.pixelSize: 16
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: ssid
                                        color: "#eceff4"
                                        font.family: wifiWindow.appFont
                                        font.pixelSize: 12
                                        font.bold: active || isSel
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: active
                                              ? "Connected • " + signal + "%"
                                              : ((security && security !== "--") ? security : "Open") + " • " + signal + "%" + (isSaved ? " • Saved" : "")
                                        color: active ? "#a3be8c" : "#8f9bb3"
                                        font.family: wifiWindow.appFont
                                        font.pixelSize: 10
                                    }
                                }

                                Text {
                                    text: active ? "Connected" : ((security && security !== "--") ? (isSaved ? "󰌾 Saved" : "󰌾") : "")
                                    color: active ? "#a3be8c" : (isSaved ? "#88c0d0" : "#ebcb8b")
                                    font.family: wifiWindow.appFont
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    wifiWindow.selectedIndex = index
                                    wifiWindow.activateNetworkAt(index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
