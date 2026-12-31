import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: root

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool isOpen: false

    // Check exact connector names & logical width with: niri msg outputs
    readonly property string primaryOut: "eDP-1"
    readonly property string secondaryOut: "HDMI-A-1"
    // Logical X offset for the right-side screen (typically primary logical width, e.g. 1536 or 1920)
    readonly property int secondaryOffsetX: 1536

    // Tracked display state
    property bool secondaryConnected: false
    property string lastModeId: "pc" // "pc" | "duplicate" | "extend" | "second"

    anchors {
        top: true
        right: true
    }
    margins {
        top: 0
        right: 5
    }
    implicitWidth: 296
    implicitHeight: 374
    color: "transparent"
    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    // Nord palette
    readonly property color bg: "#2e3440"
    readonly property color surface: "#3b4252"
    readonly property color surfaceHover: "#434c5e"
    readonly property color border: "#4c566a"
    readonly property color fg: "#eceff4"
    readonly property color fgMuted: "#d8dee9"
    readonly property color accent: "#88c0d0"

    property int selectedIndex: 0
    property string statusMessage: ""

    readonly property var modes: [
        {
            id: "pc",
            icon: "󰌢",
            title: "PC screen only",
            desc: primaryOut + " only",
            cmd: `pkill -x wl-mirror 2>/dev/null || true; niri msg output "${primaryOut}" on; niri msg output "${primaryOut}" position set 0 0 2>/dev/null || true; niri msg output "${secondaryOut}" off`
        },
        {
            id: "duplicate",
            icon: "󰍺",
            title: "Duplicate",
            desc: "Mirror to " + secondaryOut,
            cmd: `pkill -x wl-mirror 2>/dev/null || true; niri msg output "${primaryOut}" on; niri msg output "${primaryOut}" position set 0 0 2>/dev/null || true; niri msg output "${secondaryOut}" on; niri msg output "${secondaryOut}" position set ${secondaryOffsetX} 0 2>/dev/null || true; sleep 0.25; wl-mirror --fullscreen-output "${secondaryOut}" "${primaryOut}" >/dev/null 2>&1 &`
        },
        {
            id: "extend",
            icon: "󰶐",
            title: "Extend",
            desc: secondaryOut + " on right",
            cmd: `pkill -x wl-mirror 2>/dev/null || true; niri msg output "${primaryOut}" on; niri msg output "${primaryOut}" position set 0 0 2>/dev/null || true; niri msg output "${secondaryOut}" on; niri msg output "${secondaryOut}" position set ${secondaryOffsetX} 0 2>/dev/null || true`
        },
        {
            id: "second",
            icon: "󰐰",
            title: "Second screen",
            desc: secondaryOut + " only",
            cmd: `pkill -x wl-mirror 2>/dev/null || true; niri msg output "${secondaryOut}" on; niri msg output "${secondaryOut}" position set 0 0 2>/dev/null || true; niri msg output "${primaryOut}" off`
        }
    ]

    function open() {
        selectedIndex = 0
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        refreshOutputs()
        focusTimer.restart()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        focusTimer.stop()
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    function refreshOutputs() {
        outputCheckProc.running = false
        outputCheckProc.running = true
    }

    function fallbackToPcOnly() {
        root.lastModeId = "pc"
        root.statusMessage = root.secondaryOut + " unplugged -> PC screen only"
        runner.running = false
        runner.command = [
            "sh", "-c",
            `pkill -x wl-mirror 2>/dev/null || true; niri msg output "${root.primaryOut}" on; niri msg output "${root.primaryOut}" position set 0 0 2>/dev/null || true; niri msg output "${root.secondaryOut}" off`
        ]
        runner.running = true
    }

    function applyMode(index) {
        if (index < 0 || index >= modes.length) return
        let m = modes[index]
        root.lastModeId = m.id
        statusMessage = "Applying " + m.title + "..."
        runner.running = false
        runner.command = ["sh", "-c", m.cmd]
        runner.running = true
        close()
    }

    Timer {
        id: focusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (root.isOpen) {
                keyScope.focus = true
                keyScope.forceActiveFocus()
            }
        }
    }

    // Poll active/connected outputs so unplugging HDMI reverts "Second screen" to "PC screen only"
    Timer {
        id: outputPollTimer
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshOutputs()
    }

    Process {
        id: outputCheckProc
        running: false
        command: [
            "sh", "-c",
            `niri msg outputs 2>/dev/null | grep -q "(${root.secondaryOut})" && echo 1 || echo 0`
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let connectedNow = (text.trim() === "1")
                let wasConnected = root.secondaryConnected
                root.secondaryConnected = connectedNow

                if (wasConnected && !connectedNow && root.lastModeId === "second") {
                    root.fallbackToPcOnly()
                }
            }
        }
    }

    Process {
        id: runner
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                let err = text.trim()
                if (err) root.statusMessage = err.split("\n")[0]
            }
        }
    }

    IpcHandler {
        target: "projectMenu"

        function toggle(): void {
            root.toggle()
        }

        function open(): void {
            root.open()
        }

        function close(): void {
            root.close()
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: drawerCard; property: "opacity"; from: 0.0; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
        NumberAnimation { target: drawerCard; property: "scale"; from: 0.96; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
        onFinished: {
            if (root.isOpen) {
                keyScope.focus = true
                keyScope.forceActiveFocus()
            }
        }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: drawerCard; property: "opacity"; to: 0.0; duration: 110; easing.type: Easing.InCubic }
        NumberAnimation { target: drawerCard; property: "scale"; to: 0.96; duration: 110; easing.type: Easing.InCubic }
        onFinished: root.isOpen = false
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.close()
                event.accepted = true
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                root.selectedIndex = (root.selectedIndex - 1 + root.modes.length) % root.modes.length
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                root.selectedIndex = (root.selectedIndex + 1) % root.modes.length
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.applyMode(root.selectedIndex)
                event.accepted = true
            }
        }

        Rectangle {
            id: shadow
            x: 4
            y: 20
            width: parent.width + 6
            height: parent.height - 22
            radius: 15
            color: "#00000066"
        }

        Rectangle {
            id: drawerCard
            anchors.fill: parent
            anchors.topMargin: 16
            anchors.rightMargin: 2
            anchors.bottomMargin: 14
            radius: 12
            color: "transparent"
            border.width: 0
            clip: false
            opacity: 0.0
            scale: 0.96
            transformOrigin: Item.TopRight

            MergedCardBg { side: "right"; radius: 12; fillet: 12; wallOverlap: 3; color: "#2e3440" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Project"
                        color: root.fg
                        font.family: root.appFont
                        font.pixelSize: 16
                        font.bold: true
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        width: 22
                        height: 22
                        radius: 6
                        color: closeM.containsMouse ? "#bf616a" : root.surface
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeM.containsMouse ? "#242933" : root.fgMuted
                            font.family: root.appFont
                            font.pixelSize: 10
                            font.bold: true
                        }

                        MouseArea {
                            id: closeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.close()
                        }
                    }
                }

                Repeater {
                    model: root.modes

                    delegate: Rectangle {
                        required property int index
                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 8
                        color: (root.selectedIndex === index || mouse.containsMouse)
                               ? root.surfaceHover
                               : root.surface
                        border.color: root.selectedIndex === index ? root.accent : "transparent"
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: modelData.icon
                                color: root.selectedIndex === index ? root.accent : root.fg
                                font.family: root.appFont
                                font.pixelSize: 18
                            }

                            ColumnLayout {
                                spacing: 1
                                Layout.fillWidth: true

                                Text {
                                    text: modelData.title
                                    color: root.fg
                                    font.family: root.appFont
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Text {
                                    text: modelData.desc
                                    color: root.fgMuted
                                    font.family: root.appFont
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedIndex = index
                            onClicked: root.applyMode(index)
                        }
                    }
                }

                Text {
                    text: root.statusMessage || "j/k • Enter • Esc"
                    color: root.statusMessage ? "#ebcb8b" : root.fgMuted
                    font.family: root.appFont
                    font.pixelSize: 10
                    opacity: root.statusMessage ? 1.0 : 0.7
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
    }
}
