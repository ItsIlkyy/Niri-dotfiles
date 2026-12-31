import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: wifiWindow

    property string appFont: "FiraCode Nerd Font"

    // Color palette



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

    property string activeDnsMode: "auto"
    property string activeConName: ""
    property bool customDnsMode: false
    property string customDnsValue: ""

    readonly property string credsFile: (Quickshell.env("HOME") || "/home/" + (Quickshell.env("USER") || "zb")) + "/.config/quickshell/state/wifi_passwords.json"

    readonly property var dnsPresets: [
        { id: "auto",       label: "Auto",       dns: "" },
        { id: "cloudflare", label: "Cloudflare", dns: "1.1.1.1 1.0.0.1" },
        { id: "quad9",      label: "Quad9",      dns: "9.9.9.9 149.112.112.112" },
        { id: "adguard",    label: "AdGuard",    dns: "94.140.14.14 94.140.15.15" },
        { id: "nextdns",    label: "NextDNS",    dns: "45.90.28.0 45.90.30.0" },
        { id: "custom",     label: "Custom",     dns: "" }
    ]

    anchors {
        bottom: true
        left: true
    }
    margins {
        left: 0
        bottom: 0
    }
    implicitWidth: 384
    implicitHeight: (customDnsMode ? 466 : 430) + 30
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    ListModel {
        id: wifiModel
    }

    function focusList() {
        passwordInput.focus = false
        customDnsInput.focus = false
        rootScope.focus = true
        rootScope.forceActiveFocus()
    }

    function focusCustomDns() {
        passwordInput.focus = false
        rootScope.focus = false
        customDnsInput.focus = true
        customDnsInput.forceActiveFocus()
    }

    function open() {
        if (isOpen) {
            focusList()
            loadSavedPasswords()
            refreshDnsStatus()
            triggerScan(false)
            return
        }
        passwordMode = false
        customDnsMode = false
        peekPassword = false
        passwordInput.text = ""
        statusMessage = ""
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        loadSavedPasswords()
        refreshDnsStatus()
        triggerScan(false)
        focusTimer.restart()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        startScanTimer.stop()
        focusTimer.stop()
        passwordMode = false
        customDnsMode = false
        peekPassword = false
        passwordInput.text = ""
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    function refreshDnsStatus() {
        dnsStatusProc.running = false
        dnsStatusProc.running = true
    }

    function applyDnsString(label, dnsServers) {
        let cleaned = String(dnsServers || "").trim().replace(/\s+/g, " ")
        wifiWindow.statusMessage = cleaned
            ? ("Applying " + label + " (" + cleaned + ")...")
            : ("Applying " + label + "...")

        let script = ""
        if (!cleaned) {
            script =
                "con=$(nmcli -t -f NAME,TYPE,DEVICE connection show --active | awk -F: '$2==\"802-11-wireless\" || $2==\"wifi\" {print $1; exit}'); " +
                "if [ -n \"$con\" ]; then " +
                "  nmcli connection modify \"$con\" ipv4.dns \"\" ipv4.ignore-auto-dns no && nmcli connection up \"$con\"; " +
                "else echo \"No active Wi-Fi connection\"; fi"
        } else {
            script =
                "con=$(nmcli -t -f NAME,TYPE,DEVICE connection show --active | awk -F: '$2==\"802-11-wireless\" || $2==\"wifi\" {print $1; exit}'); " +
                "if [ -n \"$con\" ]; then " +
                "  nmcli connection modify \"$con\" ipv4.dns \"" + cleaned + "\" ipv4.ignore-auto-dns yes && nmcli connection up \"$con\"; " +
                "else echo \"No active Wi-Fi connection\"; fi"
        }

        dnsApplyProc.running = false
        dnsApplyProc.command = ["sh", "-c", script]
        dnsApplyProc.running = true
        focusList()
    }

    function applyDnsPreset(preset) {
        if (!preset) return
        if (preset.id === "custom") {
            wifiWindow.passwordMode = false
            wifiWindow.customDnsMode = true
            wifiWindow.activeDnsMode = "custom"
            if (customDnsInput.text.trim().length === 0 && wifiWindow.customDnsValue.length > 0) {
                customDnsInput.text = wifiWindow.customDnsValue
            }
            customDnsFocusTimer.restart()
            return
        }

        wifiWindow.customDnsMode = false
        wifiWindow.activeDnsMode = preset.id
        applyDnsString(preset.label, preset.dns)
    }

    function submitCustomDns() {
        let val = customDnsInput.text.trim().replace(/\s+/g, " ")
        if (!val) {
            wifiWindow.statusMessage = "Enter at least one DNS IP (e.g. 8.8.8.8 8.8.4.4)"
            return
        }
        wifiWindow.customDnsValue = val
        wifiWindow.activeDnsMode = "custom"
        wifiWindow.customDnsMode = false
        applyDnsString("Custom DNS", val)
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
        customDnsMode = false
        peekPassword = false
        statusMessage = nextOn ? "Enabling Wi-Fi..." : "Disabling Wi-Fi..."
        actionProc.running = false
        actionProc.command = ["nmcli", "radio", "wifi", nextOn ? "on" : "off"]
        actionProc.running = true
        radioSyncTimer.restart()
    }

    function disconnectCurrent() {
        passwordMode = false
        customDnsMode = false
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
            customDnsMode = false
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
        customDnsMode = false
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
            if (wifiWindow.isOpen && !wifiWindow.passwordMode && !wifiWindow.customDnsMode) {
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
                customDnsInput.focus = false
                passwordInput.focus = true
                passwordInput.forceActiveFocus()
            }
        }
    }

    Timer {
        id: customDnsFocusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (wifiWindow.isOpen && wifiWindow.customDnsMode) {
                wifiWindow.focusCustomDns()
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
        onTriggered: {
            wifiWindow.refreshDnsStatus()
            wifiWindow.triggerScan(true)
        }
    }

    Timer {
        id: refreshTimer
        interval: 1400
        repeat: false
        onTriggered: {
            wifiWindow.refreshDnsStatus()
            wifiWindow.triggerScan(false)
        }
    }

    Process {
        id: dnsStatusProc
        running: false
        command: [
            "sh", "-c",
            "con=$(nmcli -t -f NAME,TYPE,DEVICE connection show --active | awk -F: '$2==\"802-11-wireless\" || $2==\"wifi\" {print $1; exit}'); " +
            "dns=$(nmcli -g ipv4.dns connection show \"$con\" 2>/dev/null); " +
            "printf '%s|%s' \"$con\" \"$dns\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.trim().split("|")
                wifiWindow.activeConName = parts[0] || ""
                let cur = (parts[1] || "").trim()
                if (cur.indexOf("1.1.1.1") !== -1) wifiWindow.activeDnsMode = "cloudflare"
                else if (cur.indexOf("9.9.9.9") !== -1) wifiWindow.activeDnsMode = "quad9"
                else if (cur.indexOf("94.140.14.14") !== -1) wifiWindow.activeDnsMode = "adguard"
                else if (cur.indexOf("45.90.28.") !== -1 || cur.indexOf("45.90.30.") !== -1) wifiWindow.activeDnsMode = "nextdns"
                else if (cur.length > 0) {
                    wifiWindow.activeDnsMode = "custom"
                    wifiWindow.customDnsValue = cur
                } else {
                    wifiWindow.activeDnsMode = "auto"
                }
            }
        }
    }

    Process {
        id: dnsApplyProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                if (out) wifiWindow.statusMessage = out.split("\n")[0]
                wifiWindow.refreshDnsStatus()
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                let err = text.trim()
                if (err) wifiWindow.statusMessage = err.split("\n")[0]
                wifiWindow.refreshDnsStatus()
            }
        }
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
            if (!wifiWindow.passwordMode && !wifiWindow.customDnsMode) wifiWindow.focusList()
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
                } else if (wifiWindow.customDnsMode) {
                    wifiWindow.customDnsMode = false
                    wifiWindow.statusMessage = "Cancelled custom DNS"
                    wifiWindow.refreshDnsStatus()
                    wifiWindow.focusList()
                } else {
                    wifiWindow.close()
                }
                event.accepted = true
                return
            }

            if (wifiWindow.passwordMode || wifiWindow.customDnsMode) return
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
            id: shadow
            x: 4
            y: 16
            width: parent.width - 8
            height: parent.height - 22
            radius: 17
            color: "#00000066"
        }

        Rectangle {
            id: card
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.bottomMargin: 18
            radius: 14
            color: "transparent"
            border.width: 0
            clip: false
            opacity: 0.0
            scale: 0.96
            transformOrigin: Item.Left

            MergedCardBg { side: "left"; radius: 14; fillet: 10; wallOverlap: 3; color: "#2e3440" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    Layout.maximumHeight: 28
                    spacing: 8

                    Text {
                        text: wifiWindow.wifiEnabled ? "󰤨" : "󰤭"
                        color: wifiWindow.wifiEnabled ? "#88c0d0" : "#bf616a"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 18
                    }

                    Text {
                        text: "Wi-Fi Networks"
                        color: "#eceff4"
                        font.family: wifiWindow.appFont
                        font.pixelSize: 15
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        height: 24
                        width: radioBadgeTxt.implicitWidth + 14
                        radius: 7
                        color: wifiWindow.wifiEnabled ? "#3b4252" : "#bf616a"
                        border.width: 1
                        border.color: wifiWindow.wifiEnabled ? "#88c0d0" : "#bf616a"

                        Text {
                            id: radioBadgeTxt
                            anchors.centerIn: parent
                            text: wifiWindow.wifiEnabled ? "On (t)" : "Off (t)"
                            color: wifiWindow.wifiEnabled ? "#88c0d0" : "#242933"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 10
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
                        width: 24
                        height: 24
                        radius: 7
                        color: closeM.containsMouse ? "#bf616a" : "#3b4252"

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeM.containsMouse ? "#242933" : "#d8dee9"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 11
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

                // DNS selector grid for active Wi-Fi connection
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 74
                    Layout.maximumHeight: 74
                    radius: 9
                    color: "#242933"
                    border.width: 1
                    border.color: "#3b4252"
                    visible: wifiWindow.wifiEnabled

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 14
                            spacing: 6

                            Text {
                                text: "󰒍 DNS"
                                color: "#88c0d0"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: wifiWindow.activeDnsMode === "custom" && wifiWindow.customDnsValue
                                      ? wifiWindow.customDnsValue
                                      : (wifiWindow.activeConName || "")
                                color: "#7b88a1"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            columns: 3
                            columnSpacing: 5
                            rowSpacing: 4

                            Repeater {
                                model: wifiWindow.dnsPresets

                                Rectangle {
                                    required property var modelData
                                    readonly property bool isActiveDns: wifiWindow.activeDnsMode === modelData.id
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 6
                                    color: isActiveDns ? "#434c5e" : (dnsMouse.containsMouse ? "#353c4a" : "#2e3440")
                                    border.width: isActiveDns ? 1 : 0
                                    border.color: modelData.id === "custom" ? "#ebcb8b" : "#88c0d0"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: isActiveDns
                                               ? (modelData.id === "custom" ? "#ebcb8b" : "#88c0d0")
                                               : "#d8dee9"
                                        font.family: wifiWindow.appFont
                                        font.pixelSize: 10
                                        font.bold: isActiveDns
                                    }

                                    MouseArea {
                                        id: dnsMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wifiWindow.applyDnsPreset(modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                // Custom DNS input bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    Layout.maximumHeight: 36
                    radius: 9
                    visible: wifiWindow.customDnsMode
                    color: "#242933"
                    border.width: 2
                    border.color: "#ebcb8b"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "󰒍"
                            color: "#ebcb8b"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 12
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Custom DNS (e.g. 8.8.8.8 8.8.4.4)..."
                                color: "#7b88a1"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                width: parent.width
                                visible: customDnsInput.text.length === 0
                            }

                            TextInput {
                                id: customDnsInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#eceff4"
                                selectionColor: "#5e81ac"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 11
                                clip: true

                                Keys.onReturnPressed: event => {
                                    wifiWindow.submitCustomDns()
                                    event.accepted = true
                                }
                                Keys.onEscapePressed: event => {
                                    wifiWindow.customDnsMode = false
                                    wifiWindow.statusMessage = "Cancelled custom DNS"
                                    wifiWindow.refreshDnsStatus()
                                    wifiWindow.focusList()
                                    event.accepted = true
                                }
                            }
                        }

                        Rectangle {
                            height: 22
                            width: applyDnsTxt.implicitWidth + 12
                            radius: 6
                            color: "#ebcb8b"

                            Text {
                                id: applyDnsTxt
                                anchors.centerIn: parent
                                text: "Apply"
                                color: "#242933"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: wifiWindow.submitCustomDns()
                            }
                        }
                    }
                }

                // Password bar with Peek button + Forget option
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    Layout.maximumHeight: 38
                    radius: 9
                    visible: wifiWindow.passwordMode
                    color: "#242933"
                    border.width: 2
                    border.color: "#88c0d0"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "󰌾"
                            color: "#ebcb8b"
                            font.family: wifiWindow.appFont
                            font.pixelSize: 13
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Password for " + wifiWindow.pendingSsid + "..."
                                color: "#7b88a1"
                                font.family: wifiWindow.appFont
                                font.pixelSize: 11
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
                                font.pixelSize: 11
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

                        Rectangle {
                            height: 24
                            width: peekTxt.implicitWidth + 10
                            radius: 6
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

                        Rectangle {
                            visible: !!wifiWindow.savedPasswords[wifiWindow.pendingSsid]
                            height: 24
                            width: forgetTxt.implicitWidth + 10
                            radius: 6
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
                    Layout.preferredHeight: 20
                    Layout.maximumHeight: 20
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
                        spacing: 6
                        model: wifiModel
                        visible: wifiWindow.wifiEnabled && wifiWindow.netCount > 0

                        delegate: Rectangle {
                            width: ListView.view.width
                            height: 46
                            radius: 10
                            readonly property bool isSel: index === wifiWindow.selectedIndex && !wifiWindow.passwordMode && !wifiWindow.customDnsMode
                            readonly property bool isSaved: !!wifiWindow.savedPasswords[ssid]
                            color: isSel ? "#434c5e" : "#3b4252"
                            border.width: isSel ? 2 : 1
                            border.color: isSel ? "#88c0d0" : (active ? "#a3be8c" : "#4c566a")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: active ? "󰤨" : (signal >= 50 ? "󰤢" : "󰤟")
                                    color: active ? "#a3be8c" : "#88c0d0"
                                    font.family: wifiWindow.appFont
                                    font.pixelSize: 15
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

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
                                    font.pixelSize: 10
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
