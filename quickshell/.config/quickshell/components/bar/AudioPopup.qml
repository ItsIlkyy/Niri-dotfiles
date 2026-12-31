import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: audioWindow

    property string appFont: "FiraCode Nerd Font"
    property bool isOpen: false

    // Color palette




    property int sinkVol: 50
    property bool sinkMuted: false
    property int sourceVol: 50
    property bool sourceMuted: false

    ListModel {
        id: sinkListModel
    }

    anchors {
        bottom: true
        left: true
    }
    margins {
        left: 0
        bottom: 0
    }
    implicitWidth: 300
    implicitHeight: 330
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function open() {
        if (isOpen) {
            refreshAll()
            liveSyncTimer.start()
            rootScope.forceActiveFocus()
            return
        }
        closeAnim.stop()
        isOpen = true
        refreshAll()
        liveSyncTimer.start()
        openAnim.restart()
        rootScope.forceActiveFocus()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        liveSyncTimer.stop()
        syncTimer.stop()
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    function refreshAll() {
        if (!sinkProbe.running) sinkProbe.running = true
        if (!sourceProbe.running) sourceProbe.running = true
        if (!devicesProbe.running) devicesProbe.running = true
    }

    function setSinkVolume(pct) {
        let clamped = Math.max(0, Math.min(100, Math.round(pct)))
        sinkVol = clamped
        sinkMuted = false
        actionProc.running = false
        actionProc.command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (clamped / 100.0).toFixed(2)]
        actionProc.running = true
        syncTimer.restart()
    }

    function toggleSinkMute() {
        sinkMuted = !sinkMuted
        actionProc.running = false
        actionProc.command = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
        actionProc.running = true
        syncTimer.restart()
    }

    function setSourceVolume(pct) {
        let clamped = Math.max(0, Math.min(100, Math.round(pct)))
        sourceVol = clamped
        sourceMuted = false
        actionProc.running = false
        actionProc.command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", (clamped / 100.0).toFixed(2)]
        actionProc.running = true
        syncTimer.restart()
    }

    function toggleSourceMute() {
        sourceMuted = !sourceMuted
        actionProc.running = false
        actionProc.command = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
        actionProc.running = true
        syncTimer.restart()
    }

    function switchSink(nodeId) {
        actionProc.running = false
        actionProc.command = ["wpctl", "set-default", String(nodeId)]
        actionProc.running = true
        syncTimer.restart()
    }

    // Polls PipeWire while open so external volume keybinds reflect in real time
    Timer {
        id: liveSyncTimer
        interval: 350
        repeat: true
        running: audioWindow.isOpen && !closeAnim.running
        onTriggered: audioWindow.refreshAll()
    }

    Timer {
        id: syncTimer
        interval: 120
        repeat: false
        onTriggered: audioWindow.refreshAll()
    }

    Process {
        id: sinkProbe
        running: false
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                audioWindow.sinkMuted = out.indexOf("[MUTED]") !== -1
                let m = out.match(/([0-9]+\.[0-9]+)/)
                if (m) audioWindow.sinkVol = Math.round(parseFloat(m[1]) * 100)
            }
        }
    }

    Process {
        id: sourceProbe
        running: false
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                audioWindow.sourceMuted = out.indexOf("[MUTED]") !== -1
                let m = out.match(/([0-9]+\.[0-9]+)/)
                if (m) audioWindow.sourceVol = Math.round(parseFloat(m[1]) * 100)
            }
        }
    }

    Process {
        id: devicesProbe
        running: false
        command: [
            "sh", "-c",
            "wpctl status | awk '/Sinks:/,/Sources:/ { if ($0 ~ /[0-9]+\\./) print $0 }'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                sinkListModel.clear()
                let lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    let clean = lines[i].replace(/[│├└─]/g, "").trim()
                    if (!clean) continue
                    let isDef = clean.startsWith("*")
                    clean = clean.replace(/^\*\s*/, "")
                    let m = clean.match(/^([0-9]+)\.\s+(.+?)(?:\s+\[vol:.*)?$/)
                    if (m) {
                        sinkListModel.append({
                            nodeId: m[1],
                            name: m[2].trim(),
                            active: isDef
                        })
                    }
                }
            }
        }
    }

    Process {
        id: actionProc
        running: false
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.04 }
        NumberAnimation { target: card; property: "y"; from: 8; to: 0; duration: 140; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: card; property: "opacity"; to: 0.0; duration: 100; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "scale"; to: 0.96; duration: 100; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "y"; to: 8; duration: 100; easing.type: Easing.InCubic }
        onFinished: audioWindow.isOpen = false
    }

    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                audioWindow.close()
                event.accepted = true
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                audioWindow.setSinkVolume(audioWindow.sinkVol - 5)
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                audioWindow.setSinkVolume(audioWindow.sinkVol + 5)
                event.accepted = true
            } else if (event.key === Qt.Key_M) {
                audioWindow.toggleSinkMute()
                event.accepted = true
            }
        }

        Rectangle {
            id: shadow
            x: 4
            y: 16
            width: parent.width - 8
            height: parent.height - 22
            radius: 16
            color: "#00000066"
        }

        Rectangle {
            id: card
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.bottomMargin: 18
            radius: 13
            color: "transparent"
            border.width: 0
            clip: false
            opacity: 0.0
            scale: 0.96
            transformOrigin: Item.BottomRight

            MergedCardBg { side: "left"; radius: 13; fillet: 10; wallOverlap: 3; color: "#2e3440" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                // Compact Header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    spacing: 6

                    Text {
                        text: audioWindow.sinkMuted ? "󰖁" : "󰕾"
                        color: audioWindow.sinkMuted ? "#bf616a" : "#88c0d0"
                        font.family: audioWindow.appFont
                        font.pixelSize: 15
                    }

                    Text {
                        text: "Audio"
                        color: "#eceff4"
                        font.family: audioWindow.appFont
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        width: 20
                        height: 20
                        radius: 6
                        color: closeM.containsMouse ? "#bf616a" : "#3b4252"

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeM.containsMouse ? "#242933" : "#d8dee9"
                            font.family: audioWindow.appFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                        MouseArea {
                            id: closeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: audioWindow.close()
                        }
                    }
                }

                // Compact Output Slider
                Rectangle {
                    Layout.fillWidth: true
                    height: 44
                    radius: 9
                    color: "#242933"
                    border.width: 1
                    border.color: "#3b4252"

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 6
                        anchors.bottomMargin: 6
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: audioWindow.sinkMuted ? "Output (Muted)" : "Output"
                                color: audioWindow.sinkMuted ? "#bf616a" : "#eceff4"
                                font.family: audioWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: audioWindow.sinkMuted ? "Mute" : (audioWindow.sinkVol + "%")
                                color: audioWindow.sinkMuted ? "#bf616a" : "#88c0d0"
                                font.family: audioWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                width: 18
                                height: 18
                                radius: 5
                                color: audioWindow.sinkMuted ? "#bf616a" : "#3b4252"

                                Text {
                                    anchors.centerIn: parent
                                    text: audioWindow.sinkMuted ? "󰖁" : "󰕾"
                                    color: audioWindow.sinkMuted ? "#242933" : "#88c0d0"
                                    font.family: audioWindow.appFont
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: audioWindow.toggleSinkMute()
                                }
                            }

                            Rectangle {
                                id: outTrack
                                Layout.fillWidth: true
                                height: 6
                                radius: 3
                                color: "#3b4252"

                                Rectangle {
                                    width: parent.width * (Math.min(100, Math.max(0, audioWindow.sinkVol)) / 100)
                                    height: parent.height
                                    radius: 3
                                    color: audioWindow.sinkMuted ? "#bf616a" : "#88c0d0"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.topMargin: -6
                                    anchors.bottomMargin: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => audioWindow.setSinkVolume((mouse.x / outTrack.width) * 100)
                                    onPositionChanged: mouse => {
                                        if (pressed) audioWindow.setSinkVolume((mouse.x / outTrack.width) * 100)
                                    }
                                    onWheel: wheel => {
                                        audioWindow.setSinkVolume(audioWindow.sinkVol + (wheel.angleDelta.y > 0 ? 5 : -5))
                                    }
                                }
                            }
                        }
                    }
                }

                // Compact Microphone Slider
                Rectangle {
                    Layout.fillWidth: true
                    height: 44
                    radius: 9
                    color: "#242933"
                    border.width: 1
                    border.color: "#3b4252"

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 6
                        anchors.bottomMargin: 6
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: audioWindow.sourceMuted ? "Mic (Muted)" : "Mic"
                                color: audioWindow.sourceMuted ? "#bf616a" : "#eceff4"
                                font.family: audioWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: audioWindow.sourceMuted ? "Mute" : (audioWindow.sourceVol + "%")
                                color: audioWindow.sourceMuted ? "#bf616a" : "#a3be8c"
                                font.family: audioWindow.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                width: 18
                                height: 18
                                radius: 5
                                color: audioWindow.sourceMuted ? "#bf616a" : "#3b4252"

                                Text {
                                    anchors.centerIn: parent
                                    text: audioWindow.sourceMuted ? "󰍭" : "󰍬"
                                    color: audioWindow.sourceMuted ? "#242933" : "#a3be8c"
                                    font.family: audioWindow.appFont
                                    font.pixelSize: 11
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: audioWindow.toggleSourceMute()
                                }
                            }

                            Rectangle {
                                id: inTrack
                                Layout.fillWidth: true
                                height: 6
                                radius: 3
                                color: "#3b4252"

                                Rectangle {
                                    width: parent.width * (Math.min(100, Math.max(0, audioWindow.sourceVol)) / 100)
                                    height: parent.height
                                    radius: 3
                                    color: audioWindow.sourceMuted ? "#bf616a" : "#a3be8c"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.topMargin: -6
                                    anchors.bottomMargin: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => audioWindow.setSourceVolume((mouse.x / inTrack.width) * 100)
                                    onPositionChanged: mouse => {
                                        if (pressed) audioWindow.setSourceVolume((mouse.x / inTrack.width) * 100)
                                    }
                                    onWheel: wheel => {
                                        audioWindow.setSourceVolume(audioWindow.sourceVol + (wheel.angleDelta.y > 0 ? 5 : -5))
                                    }
                                }
                            }
                        }
                    }
                }

                // Compact Output Device List
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 3
                    model: sinkListModel

                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 24
                        radius: 6
                        color: active ? "#434c5e" : (devMouse.containsMouse ? "#353c4a" : "#242933")
                        border.width: active ? 1 : 0
                        border.color: "#88c0d0"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7
                            anchors.rightMargin: 7
                            spacing: 5

                            Text {
                                text: active ? "󰄬" : "󰓃"
                                color: active ? "#a3be8c" : "#7b88a1"
                                font.family: audioWindow.appFont
                                font.pixelSize: 10
                            }

                            Text {
                                Layout.fillWidth: true
                                text: name
                                color: active ? "#eceff4" : "#d8dee9"
                                font.family: audioWindow.appFont
                                font.pixelSize: 10
                                font.bold: active
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: devMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: audioWindow.switchSink(nodeId)
                        }
                    }
                }
            }
        }
    }
}
