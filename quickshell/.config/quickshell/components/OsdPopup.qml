import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

Scope {
    id: osdRoot

    property string appFont: "FiraCode Nerd Font"

    // Color palette


    property bool isOpen: false
    property string kind: "volume" // "volume", "mic", "brightness", "kbd", "media", "capslock"
    property int percent: 0
    property bool muted: false
    property bool capsOn: false
    property int kbdLevel: 0
    property int kbdMax: 2
    property bool hwWatcherHealthy: false
    property string mediaText: ""
    property string mediaIcon: "󰐊"

    readonly property bool isSliderKind: kind === "volume" || kind === "mic" || kind === "brightness" || kind === "kbd"
    readonly property color accentColor: {
        if (kind === "brightness" || kind === "kbd") return "#ebcb8b"
        if (kind === "media") return "#b48ead"
        if (kind === "capslock") return capsOn ? "#a3be8c" : "#4c566a"
        return muted ? "#bf616a" : "#88c0d0"
    }

    readonly property string kbdBasePath: "/sys/class/leds/tpacpi::kbd_backlight"
    readonly property string kbdHwChangedPath: kbdBasePath + "/brightness_hw_changed"
    readonly property string kbdBrightnessPath: kbdBasePath + "/brightness"
    readonly property string kbdMaxPath: kbdBasePath + "/max_brightness"
    readonly property string capsLedPath: "/sys/class/leds/input4::capslock/brightness"

    function clampPct(val) {
        return Math.max(0, Math.min(100, Math.round(val)))
    }

    function showOsd() {
        hideTimer.restart()
        if (!isOpen) {
            closeAnim.stop()
            isOpen = true
            openAnim.restart()
        }
    }

    function applyKbdLevel(rawCur, rawMax) {
        let parsedMax = parseInt(String(rawMax || "").trim())
        let maxVal = (!isNaN(parsedMax) && parsedMax > 0) ? parsedMax : 2

        let parsedCur = parseInt(String(rawCur || "").trim())
        let curVal = isNaN(parsedCur) ? 0 : Math.max(0, Math.min(maxVal, parsedCur))

        osdRoot.kbdMax = maxVal
        osdRoot.kbdLevel = curVal
        osdRoot.percent = Math.round((curVal / maxVal) * 100)
        osdRoot.muted = (curVal === 0)
        osdRoot.kind = "kbd"
        osdRoot.showOsd()
    }

    function applyCapsState(rawState) {
        let val = parseInt(String(rawState || "").trim(), 10)
        osdRoot.capsOn = (!isNaN(val) && val > 0)
        osdRoot.kind = "capslock"
        osdRoot.showOsd()
    }

    function triggerVolume(deltaPct, toggleMuteFlag) {
        kind = "volume"
        if (toggleMuteFlag) {
            muted = !muted
        } else {
            muted = false
            if (typeof deltaPct === "number") {
                percent = clampPct(percent + deltaPct)
            }
        }
        showOsd()
        volProbe.running = false
        volProbe.running = true
    }

    function triggerMic(toggleMuteFlag) {
        kind = "mic"
        if (toggleMuteFlag) {
            muted = !muted
        }
        showOsd()
        micProbe.running = false
        micProbe.running = true
    }

    function triggerBrightness(deltaPct) {
        kind = "brightness"
        muted = false
        if (typeof deltaPct === "number") {
            percent = clampPct(percent + deltaPct)
        }
        showOsd()
        brightProbe.running = false
        brightProbe.running = true
    }

    function triggerKbd() {
        kind = "kbd"
        kbdProbe.running = false
        kbdProbe.running = true
    }

    function triggerMedia(action) {
        kind = "media"
        if (action === "next") {
            mediaIcon = "󰒭"
            mediaText = "Next Track"
            showOsd()
            return
        }
        if (action === "prev") {
            mediaIcon = "󰒮"
            mediaText = "Previous Track"
            showOsd()
            return
        }
        mediaIcon = (mediaIcon === "󰐊") ? "󰏤" : "󰐊"
        if (mediaText.length === 0) {
            mediaText = "Playback"
        }
        showOsd()
        mediaProbe.running = false
        mediaProbe.running = true
    }

    function triggerCapsLock() {
        kind = "capslock"
        capsDelayTimer.restart()
    }

    IpcHandler {
        target: "osd"
        function volume(arg: string): void {
            if (arg === "up") osdRoot.triggerVolume(5, false)
            else if (arg === "down") osdRoot.triggerVolume(-5, false)
            else if (arg === "mute") osdRoot.triggerVolume(0, true)
            else osdRoot.triggerVolume(undefined, false)
        }
        function mic(arg: string): void {
            osdRoot.triggerMic(arg === "mute")
        }
        function brightness(arg: string): void {
            if (arg === "up") osdRoot.triggerBrightness(5)
            else if (arg === "down") osdRoot.triggerBrightness(-5)
            else osdRoot.triggerBrightness(undefined)
        }
        function kbd(): void { osdRoot.triggerKbd() }
        function media(action: string): void { osdRoot.triggerMedia(action) }
        function capslock(): void { osdRoot.triggerCapsLock() }
    }

    // =========================================================
    // CAPS LOCK: Watch input4::capslock/brightness & probe directly
    // =========================================================
    FileView {
        id: capsLedFile
        path: osdRoot.capsLedPath
        watchChanges: true
        blockWrites: true

        onLoaded: {
            let val = parseInt(text().trim(), 10)
            osdRoot.capsOn = (!isNaN(val) && val > 0)
            if (osdRoot.kind === "capslock") {
                osdRoot.showOsd()
            }
        }

        onFileChanged: {
            capsLedFile.reload()
        }
    }

    Timer {
        id: capsDelayTimer
        interval: 50
        repeat: false
        onTriggered: {
            capsLedFile.reload()
            capsProbe.running = false
            capsProbe.running = true
        }
    }

    Process {
        id: capsProbe
        command: ["cat", osdRoot.capsLedPath]
        stdout: StdioCollector {
            onStreamFinished: {
                osdRoot.applyCapsState(text())
            }
        }
    }

    // =========================================================
    // KEYBOARD BACKLIGHT: Watch /sys/class/leds/tpacpi::kbd_backlight/brightness_hw_changed
    // =========================================================
    FileView {
        id: kbdMaxFile
        path: osdRoot.kbdMaxPath
        watchChanges: false
        blockWrites: true

        onLoaded: {
            let m = parseInt(text().trim())
            if (!isNaN(m) && m > 0) {
                osdRoot.kbdMax = m
            }
        }
    }

    FileView {
        id: kbdBrightnessFile
        path: osdRoot.kbdBrightnessPath
        watchChanges: false
        blockWrites: true

        onLoaded: {
            osdRoot.applyKbdLevel(text(), osdRoot.kbdMax)
        }
    }

    FileView {
        id: kbdHwChangedFile
        path: osdRoot.kbdHwChangedPath
        watchChanges: true
        blockWrites: true

        onLoaded: {
            osdRoot.hwWatcherHealthy = true
        }

        onFileChanged: {
            osdRoot.hwWatcherHealthy = true
            kbdMaxFile.reload()
            kbdBrightnessFile.reload()
        }

        onLoadFailed: {
            osdRoot.hwWatcherHealthy = false
        }
    }

    // =========================================================
    // FALLBACK: Monitor upower --monitor-detail for kbd_backlight changes
    // =========================================================
    Process {
        id: upowerKbdFallback
        running: !osdRoot.hwWatcherHealthy
        command: ["sh", "-c", "upower --monitor-detail 2>/dev/null || true"]

        stdout: SplitParser {
            property bool kbdSection: false

            onRead: line => {
                let trimmed = line.trim()
                if (trimmed.indexOf("Device:") === 0) {
                    kbdSection = (trimmed.indexOf("kbd_backlight") !== -1 || trimmed.indexOf("tpacpi") !== -1)
                    return
                }
                if (kbdSection && (trimmed.indexOf("percentage:") === 0 || trimmed.indexOf("icon-name:") === 0 || trimmed.indexOf("updated:") === 0)) {
                    kbdDebounce.restart()
                }
            }
        }
    }

    Timer {
        id: kbdDebounce
        interval: 20
        repeat: false
        onTriggered: osdRoot.triggerKbd()
    }

    Timer {
        id: hideTimer
        interval: 1700
        repeat: false
        onTriggered: {
            openAnim.stop()
            closeAnim.restart()
        }
    }

    Process {
        id: volProbe
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                osdRoot.muted = out.indexOf("[MUTED]") !== -1
                let m = out.match(/([0-9]+\.[0-9]+)/)
                if (m) {
                    osdRoot.percent = Math.round(parseFloat(m[1]) * 100)
                }
            }
        }
    }

    Process {
        id: micProbe
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                osdRoot.muted = out.indexOf("[MUTED]") !== -1
                let m = out.match(/([0-9]+\.[0-9]+)/)
                if (m) {
                    osdRoot.percent = Math.round(parseFloat(m[1]) * 100)
                }
            }
        }
    }

    Process {
        id: brightProbe
        command: [
            "sh", "-c",
            "d=$(ls -d /sys/class/backlight/* 2>/dev/null | head -n1); " +
            "if [ -n \"$d\" ]; then " +
            "  c=$(cat \"$d/brightness\"); m=$(cat \"$d/max_brightness\"); " +
            "  [ \"$m\" -gt 0 ] && echo $((c * 100 / m)) || brightnessctl -m | awk -F, '{gsub(/%/,\"\",$4); print $4}'; " +
            "else " +
            "  brightnessctl -m | awk -F, '{gsub(/%/,\"\",$4); print $4}'; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let v = parseInt(text.trim())
                if (!isNaN(v)) {
                    osdRoot.percent = v
                }
                osdRoot.muted = false
            }
        }
    }

    Process {
        id: kbdProbe
        command: [
            "sh", "-c",
            "cur=$(cat /sys/class/leds/tpacpi::kbd_backlight/brightness 2>/dev/null || echo 0); " +
            "max=$(cat /sys/class/leds/tpacpi::kbd_backlight/max_brightness 2>/dev/null || echo 2); " +
            "printf '%s:%s' \"$cur\" \"$max\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.trim().split(":")
                osdRoot.applyKbdLevel(parts[0], parts[1])
            }
        }
    }

    Process {
        id: mediaProbe
        command: [
            "sh", "-c",
            "st=$(playerctl status 2>/dev/null || echo Stopped); " +
            "tt=$(playerctl metadata title 2>/dev/null || echo ''); " +
            "printf '%s|%s' \"$st\" \"$tt\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.trim().split("|")
                let status = parts[0] || "Stopped"
                let title = parts.slice(1).join("|").trim()
                osdRoot.mediaIcon = (status === "Playing") ? "󰐊" : "󰏤"
                osdRoot.mediaText = title.length > 0 ? title : status
            }
        }
    }

    // =========================================================
    // CENTERED BOTTOM OSD POPUP (matched to batterynotify.qml)
    // =========================================================
    PanelWindow {
        id: osdWin
        visible: osdRoot.isOpen || closeAnim.running
        color: "transparent"

        anchors {
            bottom: true
        }
        margins {
            bottom: 0
        }

        implicitWidth: 380
        implicitHeight: 91

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        Rectangle {
            id: card
            anchors.fill: parent
            anchors.leftMargin: 30
            anchors.rightMargin: 30
            anchors.topMargin: 22
            anchors.bottomMargin: 7
            radius: 15
            color: "#f22e3440"

            FrameJoin { side: "bottom"; corner: "bottom-left"; radius: 15; fillet: 14; color: card.color }
            FrameJoin { side: "bottom"; corner: "bottom-right"; radius: 15; fillet: 14; color: card.color }

            CardShadow { radius: 15; blur: 22; offsetY: 7; color: "#b3000000"; bleedTop: 22; bleedLeft: 30; bleedRight: 30; bleedBottom: 0 }

            opacity: 0.0
            scale: 0.94

            ParallelAnimation {
                id: openAnim
                NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { target: card; property: "scale"; from: 0.94; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
            }

            ParallelAnimation {
                id: closeAnim
                NumberAnimation { target: card; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
                NumberAnimation { target: card; property: "scale"; to: 0.94; duration: 160; easing.type: Easing.InCubic }
                onFinished: osdRoot.isOpen = false
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Rectangle {
                    width: 36
                    height: 36
                    radius: 10
                    color: "#2e3440"
                    border.width: 1
                    border.color: osdRoot.accentColor

                    Text {
                        anchors.centerIn: parent
                        text: {
                            if (osdRoot.kind === "brightness") return "󰃠"
                            if (osdRoot.kind === "kbd") return "󰌌"
                            if (osdRoot.kind === "mic") return osdRoot.muted ? "󰍭" : "󰍬"
                            if (osdRoot.kind === "media") return osdRoot.mediaIcon
                            if (osdRoot.kind === "capslock") return osdRoot.capsOn ? "󰪛" : "󰌾"
                            if (osdRoot.muted || osdRoot.percent === 0) return "󰖁"
                            return osdRoot.percent < 50 ? "󰖀" : "󰕾"
                        }
                        color: {
                            if (osdRoot.kind === "brightness" || osdRoot.kind === "kbd") return "#ebcb8b"
                            if (osdRoot.kind === "media") return "#b48ead"
                            if (osdRoot.kind === "capslock") return osdRoot.capsOn ? "#a3be8c" : "#7b88a1"
                            return osdRoot.muted ? "#bf616a" : "#88c0d0"
                        }
                        font.family: osdRoot.appFont
                        font.pixelSize: 18
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (osdRoot.kind === "brightness") return "Brightness"
                                if (osdRoot.kind === "kbd") return "Keyboard Light"
                                if (osdRoot.kind === "mic") return "Microphone"
                                if (osdRoot.kind === "media") return osdRoot.mediaText
                                if (osdRoot.kind === "capslock") return osdRoot.capsOn ? "Caps Lock On" : "Caps Lock Off"
                                return "Volume"
                            }
                            color: "#eceff4"
                            font.family: osdRoot.appFont
                            font.pixelSize: 12
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: osdRoot.isSliderKind
                            text: {
                                if (osdRoot.kind === "kbd") {
                                    return osdRoot.kbdLevel === 0 ? "Off" : (osdRoot.kbdLevel === 1 ? "Low" : "High")
                                }
                                return osdRoot.muted ? "Mute" : (osdRoot.percent + "%")
                            }
                            color: osdRoot.accentColor
                            font.family: osdRoot.appFont
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 4
                        radius: 2
                        color: "#3b4252"
                        visible: osdRoot.isSliderKind

                        Rectangle {
                            width: parent.width * (Math.min(100, Math.max(0, osdRoot.percent)) / 100)
                            height: parent.height
                            radius: 2
                            color: osdRoot.accentColor
                            Behavior on width { NumberAnimation { duration: 120 } }
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    hideTimer.stop()
                    openAnim.stop()
                    closeAnim.restart()
                }
            }
        }
    }
}
