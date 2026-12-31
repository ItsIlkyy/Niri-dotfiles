import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Io

PanelWindow {
    id: btWindow

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool isOpen: false
    property int selectedIndex: 0
    property string activeMode: "Auto"
    property string statusMessage: ""

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: {
        if (!adapter) return false
        if (adapter.enabled !== undefined) return Boolean(adapter.enabled)
        return false
    }
    readonly property bool scanning: {
        if (!adapter) return false
        return Boolean(adapter.discovering)
    }
    readonly property var deviceList: {
        if (adapter && adapter.devices && adapter.devices.values) return adapter.devices.values
        if (Bluetooth.devices && Bluetooth.devices.values) return Bluetooth.devices.values
        return []
    }

    readonly property var modePresets: [
        { id: "Auto",       label: "Auto" },
        { id: "A2DP",       label: "A2DP" },
        { id: "AAC",        label: "AAC" },
        { id: "SBC",        label: "SBC" },
        { id: "Handsfree",  label: "Handsfree" },
        { id: "Disconnect", label: "Disconnect" }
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
    implicitHeight: 460
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function focusList() {
        rootScope.focus = true
        rootScope.forceActiveFocus()
    }

    function open() {
        if (isOpen) {
            focusList()
            startRescan()
            return
        }
        statusMessage = ""
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        if (btEnabled) startRescan()
        focusTimer.restart()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        focusTimer.stop()
        scanStopTimer.stop()
        if (adapter && adapter.discovering) adapter.discovering = false
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    function togglePower() {
        let nextOn = !btEnabled
        statusMessage = nextOn ? "Enabling Bluetooth..." : "Disabling Bluetooth..."
        if (!adapter) {
            btActionProc.running = false
            btActionProc.command = ["bluetoothctl", "power", nextOn ? "on" : "off"]
            btActionProc.running = true
            return
        }
        if (adapter.enabled !== undefined) {
            adapter.enabled = nextOn
            if (nextOn) scanSyncTimer.restart()
        } else {
            btActionProc.running = false
            btActionProc.command = ["bluetoothctl", "power", nextOn ? "on" : "off"]
            btActionProc.running = true
        }
    }

    function startRescan() {
        if (!btEnabled) return
        if (adapter && adapter.discovering !== undefined) {
            adapter.discovering = true
            scanStopTimer.restart()
        } else {
            btActionProc.running = false
            btActionProc.command = ["bluetoothctl", "--timeout", "6", "scan", "on"]
            btActionProc.running = true
        }
    }

    function isConnected(dev) {
        if (!dev) return false
        if (dev.connected !== undefined) return Boolean(dev.connected)
        if (dev.state !== undefined) return String(dev.state).toLowerCase().indexOf("connected") !== -1
        return false
    }

    function isPaired(dev) {
        if (!dev) return false
        if (dev.paired !== undefined) return Boolean(dev.paired)
        if (dev.bonded !== undefined) return Boolean(dev.bonded)
        return false
    }

    function deviceMac(dev) {
        if (!dev) return ""
        return dev.address || dev.mac || ""
    }

    function looksLikeMacOrHex(str) {
        if (!str) return false
        let s = String(str).trim()
        return /^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$/.test(s) || /^[0-9a-fA-F]{12}$/.test(s)
    }

    function rawDeviceName(dev) {
        if (!dev) return ""
        if (dev.name && String(dev.name).trim() !== "") return String(dev.name).trim()
        if (dev.alias && String(dev.alias).trim() !== "") return String(dev.alias).trim()
        return ""
    }

    function deviceTypeLabel(dev) {
        let iconName = (dev && dev.icon) ? String(dev.icon).toLowerCase() : ""
        let label = rawDeviceName(dev).toLowerCase()
        if (iconName.indexOf("headphone") !== -1 || iconName.indexOf("headset") !== -1 || iconName.indexOf("audio") !== -1 || label.indexOf("bud") !== -1 || label.indexOf("airpod") !== -1 || label.indexOf("robot") !== -1 || label.indexOf("pas ") !== -1) {
            return "Audio"
        }
        if (iconName.indexOf("mouse") !== -1 || label.indexOf("mouse") !== -1) {
            return "Mouse"
        }
        if (iconName.indexOf("keyboard") !== -1 || label.indexOf("keyboard") !== -1) {
            return "Keyboard"
        }
        if (iconName.indexOf("phone") !== -1) {
            return "Phone"
        }
        if (iconName.indexOf("game") !== -1 || iconName.indexOf("input-gaming") !== -1) {
            return "Controller"
        }
        return "Bluetooth"
    }

    function deviceLabel(dev) {
        let raw = rawDeviceName(dev)
        if (raw !== "" && !looksLikeMacOrHex(raw)) {
            return raw
        }

        let mac = raw !== "" ? raw : deviceMac(dev)
        let compact = mac.replace(/[^0-9a-fA-F]/g, "").toUpperCase()
        let suffix = compact.length >= 4 ? compact.slice(-4) : ""
        let kind = deviceTypeLabel(dev)
        let base = kind === "Bluetooth" ? "Bluetooth Device" : (kind + " Device")
        return suffix ? (base + " (" + suffix + ")") : base
    }

    function deviceIcon(dev) {
        let t = deviceTypeLabel(dev)
        if (t === "Audio") return "󰋋"
        if (t === "Mouse") return "󰍽"
        if (t === "Keyboard") return "󰌌"
        if (t === "Phone") return "󰏲"
        if (t === "Controller") return "󰊴"
        return "󰂯"
    }

    function applyModePreset(modeId) {
        btWindow.activeMode = modeId
        if (modeId === "Disconnect") {
            let dev = (selectedIndex >= 0 && selectedIndex < deviceList.length) ? deviceList[selectedIndex] : null
            if (dev && isConnected(dev)) {
                statusMessage = "Disconnecting " + deviceLabel(dev) + "..."
                if (typeof dev.disconnect === "function") dev.disconnect()
                else if (deviceMac(dev)) {
                    btActionProc.running = false
                    btActionProc.command = ["bluetoothctl", "disconnect", deviceMac(dev)]
                    btActionProc.running = true
                }
            } else {
                statusMessage = "No connected device selected"
            }
            return
        }
        if (modeId === "A2DP" || modeId === "AAC" || modeId === "SBC") {
            btActionProc.running = false
            btActionProc.command = ["pactl", "set-card-profile", "bluez_card", "a2dp-sink"]
            btActionProc.running = true
        } else if (modeId === "Handsfree") {
            btActionProc.running = false
            btActionProc.command = ["pactl", "set-card-profile", "bluez_card", "headset-head-unit"]
            btActionProc.running = true
        }
        statusMessage = "Mode: " + modeId
    }

    function activateDeviceAt(idx) {
        if (idx < 0 || idx >= deviceList.length) return
        let dev = deviceList[idx]
        if (!dev) return
        let label = deviceLabel(dev)
        if (isConnected(dev)) {
            statusMessage = "Disconnecting " + label + "..."
            if (typeof dev.disconnect === "function") {
                dev.disconnect()
                return
            }
            let mac = deviceMac(dev)
            if (mac) {
                btActionProc.running = false
                btActionProc.command = ["bluetoothctl", "disconnect", mac]
                btActionProc.running = true
            }
        } else {
            statusMessage = "Connecting to " + label + "..."
            if (typeof dev.connect === "function") {
                dev.connect()
                return
            }
            let mac = deviceMac(dev)
            if (mac) {
                btActionProc.running = false
                btActionProc.command = ["bluetoothctl", "connect", mac]
                btActionProc.running = true
            }
        }
    }

    function removeDevice(dev) {
        if (!dev) return
        let label = deviceLabel(dev)
        let mac = deviceMac(dev).replace(/-/g, ":").toUpperCase()
        statusMessage = "Removing " + label + "..."

        if (typeof dev.forget === "function") {
            dev.forget()
            return
        }
        if (typeof dev.unpair === "function") {
            dev.unpair()
            return
        }
        if (typeof dev.remove === "function") {
            dev.remove()
            return
        }
        if (mac) {
            btActionProc.running = false
            btActionProc.command = ["bluetoothctl", "remove", mac]
            btActionProc.running = true
        } else {
            statusMessage = "Cannot remove " + label + " (no address)"
        }
    }

    Timer {
        id: focusTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (btWindow.isOpen) btWindow.focusList()
        }
    }

    Timer {
        id: scanSyncTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (btWindow.isOpen && btWindow.btEnabled) btWindow.startRescan()
        }
    }

    Timer {
        id: scanStopTimer
        interval: 6000
        repeat: false
        onTriggered: {
            if (btWindow.adapter && btWindow.adapter.discovering !== undefined) {
                btWindow.adapter.discovering = false
            }
        }
    }

    Process {
        id: btActionProc
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                if (out) btWindow.statusMessage = out.split("\n")[0]
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                let err = text.trim()
                if (err) btWindow.statusMessage = err.split("\n")[0]
            }
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 170; easing.type: Easing.OutBack; easing.overshoot: 1.04 }
        NumberAnimation { target: card; property: "x"; from: -12; to: 0; duration: 160; easing.type: Easing.OutCubic }
        onFinished: {
            if (btWindow.isOpen) btWindow.focusList()
        }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: card; property: "opacity"; to: 0.0; duration: 120; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "scale"; to: 0.96; duration: 120; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "x"; to: -12; duration: 120; easing.type: Easing.InCubic }
        onFinished: btWindow.isOpen = false
    }

    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                btWindow.close()
                event.accepted = true
                return
            }

            if (event.modifiers & Qt.AltModifier) return

            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                if (btWindow.deviceList.length > 0) {
                    btWindow.selectedIndex = Math.min(btWindow.deviceList.length - 1, btWindow.selectedIndex + 1)
                    devList.positionViewAtIndex(btWindow.selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                if (btWindow.deviceList.length > 0) {
                    btWindow.selectedIndex = Math.max(0, btWindow.selectedIndex - 1)
                    devList.positionViewAtIndex(btWindow.selectedIndex, ListView.Contain)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (btWindow.btEnabled && btWindow.deviceList.length > 0) {
                    btWindow.activateDeviceAt(btWindow.selectedIndex)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_R) {
                btWindow.startRescan()
                event.accepted = true
            } else if (event.key === Qt.Key_T) {
                btWindow.togglePower()
                event.accepted = true
            } else if (event.key === Qt.Key_D) {
                if (btWindow.deviceList.length > 0 && btWindow.selectedIndex < btWindow.deviceList.length) {
                    let dev = btWindow.deviceList[btWindow.selectedIndex]
                    if (btWindow.isConnected(dev)) btWindow.activateDeviceAt(btWindow.selectedIndex)
                }
                event.accepted = true
            } else if (event.key === Qt.Key_X || event.key === Qt.Key_Delete) {
                if (btWindow.deviceList.length > 0 && btWindow.selectedIndex < btWindow.deviceList.length) {
                    btWindow.removeDevice(btWindow.deviceList[btWindow.selectedIndex])
                }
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
                        text: btWindow.btEnabled ? "󰂯" : "󰂲"
                        color: btWindow.btEnabled ? "#88c0d0" : "#bf616a"
                        font.family: btWindow.appFont
                        font.pixelSize: 18
                    }

                    Text {
                        text: "Bluetooth Devices"
                        color: "#eceff4"
                        font.family: btWindow.appFont
                        font.pixelSize: 15
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        height: 24
                        width: powerBadgeTxt.implicitWidth + 14
                        radius: 7
                        color: btWindow.btEnabled ? "#3b4252" : "#bf616a"
                        border.width: 1
                        border.color: btWindow.btEnabled ? "#88c0d0" : "#bf616a"

                        Text {
                            id: powerBadgeTxt
                            anchors.centerIn: parent
                            text: btWindow.btEnabled ? "On (t)" : "Off (t)"
                            color: btWindow.btEnabled ? "#88c0d0" : "#242933"
                            font.family: btWindow.appFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                btWindow.togglePower()
                                btWindow.focusList()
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
                            font.family: btWindow.appFont
                            font.pixelSize: 11
                            font.bold: true
                        }
                        MouseArea {
                            id: closeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: btWindow.close()
                        }
                    }
                }

                // Audio / Action preset grid
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 74
                    Layout.maximumHeight: 74
                    radius: 9
                    color: "#242933"
                    border.width: 1
                    border.color: "#3b4252"
                    visible: btWindow.btEnabled

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 14
                            spacing: 6

                            Text {
                                text: "󰋋 Audio"
                                color: "#88c0d0"
                                font.family: btWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: btWindow.adapter && btWindow.adapter.name ? btWindow.adapter.name : ""
                                color: "#7b88a1"
                                font.family: btWindow.appFont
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
                                model: btWindow.modePresets

                                Rectangle {
                                    required property var modelData
                                    readonly property bool isActiveMode: btWindow.activeMode === modelData.id && modelData.id !== "Disconnect"
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 6
                                    color: isActiveMode ? "#434c5e" : (modeMouse.containsMouse ? "#353c4a" : "#2e3440")
                                    border.width: isActiveMode ? 1 : 0
                                    border.color: "#88c0d0"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: isActiveMode ? "#88c0d0" : "#d8dee9"
                                        font.family: btWindow.appFont
                                        font.pixelSize: 10
                                        font.bold: isActiveMode
                                    }

                                    MouseArea {
                                        id: modeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: btWindow.applyModePreset(modelData.id)
                                    }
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
                        text: btWindow.scanning
                              ? "Scanning nearby devices..."
                              : (btWindow.statusMessage || "jk: move • Enter: connect • x: remove • r: rescan")
                        color: "#8f9bb3"
                        font.family: btWindow.appFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "Rescan (r)"
                        color: "#88c0d0"
                        font.family: btWindow.appFont
                        font.pixelSize: 10
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                btWindow.startRescan()
                                btWindow.focusList()
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        text: !btWindow.btEnabled
                              ? "Bluetooth is turned off (press 't' to enable)"
                              : (btWindow.scanning ? "Searching..." : "No Bluetooth devices found")
                        color: "#7b88a1"
                        font.family: btWindow.appFont
                        font.pixelSize: 12
                        visible: !btWindow.btEnabled || btWindow.deviceList.length === 0
                    }

                    ListView {
                        id: devList
                        anchors.fill: parent
                        clip: true
                        spacing: 6
                        model: btWindow.deviceList
                        visible: btWindow.btEnabled && btWindow.deviceList.length > 0

                        delegate: Rectangle {
                            width: ListView.view.width
                            height: 46
                            radius: 10
                            readonly property var dev: modelData
                            readonly property bool connected: btWindow.isConnected(dev)
                            readonly property bool paired: btWindow.isPaired(dev)
                            readonly property bool isSel: index === btWindow.selectedIndex
                            color: isSel ? "#434c5e" : "#3b4252"
                            border.width: isSel ? 2 : 1
                            border.color: isSel ? "#88c0d0" : (connected ? "#a3be8c" : "#4c566a")

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    btWindow.selectedIndex = index
                                    btWindow.activateDeviceAt(index)
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: btWindow.deviceIcon(dev)
                                    color: connected ? "#a3be8c" : "#88c0d0"
                                    font.family: btWindow.appFont
                                    font.pixelSize: 15
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: btWindow.deviceLabel(dev)
                                        color: "#eceff4"
                                        font.family: btWindow.appFont
                                        font.pixelSize: 12
                                        font.bold: connected || isSel
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: (connected ? "Connected" : (paired ? "Paired" : "Available")) + " • " + btWindow.deviceTypeLabel(dev)
                                        color: connected ? "#a3be8c" : "#8f9bb3"
                                        font.family: btWindow.appFont
                                        font.pixelSize: 10
                                    }
                                }

                                Text {
                                    visible: connected || paired
                                    text: connected ? "Connected" : "󰌾 Paired"
                                    color: connected ? "#a3be8c" : "#88c0d0"
                                    font.family: btWindow.appFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Rectangle {
                                    height: 22
                                    width: removeTxt.implicitWidth + 10
                                    radius: 6
                                    color: removeM.containsMouse ? "#bf616a" : "#2e3440"
                                    border.width: 1
                                    border.color: removeM.containsMouse ? "#bf616a" : "#4c566a"
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    Text {
                                        id: removeTxt
                                        anchors.centerIn: parent
                                        text: "Remove"
                                        color: removeM.containsMouse ? "#242933" : "#bf616a"
                                        font.family: btWindow.appFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: removeM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            btWindow.selectedIndex = index
                                            btWindow.removeDevice(dev)
                                            btWindow.focusList()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
