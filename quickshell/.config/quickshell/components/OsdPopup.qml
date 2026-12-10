import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

Scope {
    id: osdRoot

    property string appFont: "FiraCode Nerd Font"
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

    readonly property string kbdBasePath: "/sys/class/leds/tpacpi::kbd_backlight"
    readonly property string kbdHwChangedPath: kbdBasePath + "/brightness_hw_changed"
    readonly property string kbdBrightnessPath: kbdBasePath + "/brightness"
    readonly property string kbdMaxPath: kbdBasePath + "/max_brightness"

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

    function triggerVolume() {
        kind = "volume"
        volProbe.running = false
        volProbe.running = true
    }

    function triggerMic() {
        kind = "mic"
        micProbe.running = false
        micProbe.running = true
    }

    function triggerBrightness() {
        kind = "brightness"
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
        mediaProbe.running = false
        mediaProbe.running = true
    }

    function triggerCapsLock() {
        kind = "capslock"
        capsProbe.running = false
        capsProbe.running = true
    }

    IpcHandler {
        target: "osd"
        function volume(): void { osdRoot.triggerVolume() }
        function mic(): void { osdRoot.triggerMic() }
        function brightness(): void { osdRoot.triggerBrightness() }
        function kbd(): void { osdRoot.triggerKbd() }
        function media(action: string): void { osdRoot.triggerMedia(action) }
        function capslock(): void { osdRoot.triggerCapsLock() }
    }

    // =========================================================
    // PRIMARY: Watch /sys/class/leds/tpacpi::kbd_backlight/brightness_hw_changed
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

        onLoadFailed: error => {
            osdRoot.hwWatcherHealthy = false
        }
    }

    // =========================================================
    // FALLBACK: Monitor upower --monitor-detail for kbd_backlight changes
    // (Active when brightness_hw_changed is unavailable or silent on sysfs)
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
        interval: 40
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
        command: ["sh", "-c", "wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || echo 'Volume: 0.00'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                osdRoot.muted = out.indexOf("[MUTED]") !== -1
                let m = out.match(/([0-9]+\.[0-9]+)/)
                osdRoot.percent = m ? Math.round(parseFloat(m[1]) * 100) : 0
                osdRoot.showOsd()
            }
        }
    }

    Process {
        id: micProbe
        command: ["sh", "-c", "wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || echo 'Volume: 0.00'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let out = text.trim()
                osdRoot.muted = out.indexOf("[MUTED]") !== -1
                let m = out.match(/([0-9]+\.[0-9]+)/)
                osdRoot.percent = m ? Math.round(parseFloat(m[1]) * 100) : 0
                osdRoot.showOsd()
            }
        }
    }

    Process {
        id: brightProbe
        command: [
            "sh", "-c",
            "cur=$(brightnessctl get 2>/dev/null || echo 0); " +
            "max=$(brightnessctl max 2>/dev/null || echo 100); " +
            "awk -v c=\"$cur\" -v m=\"$max\" 'BEGIN{ if (m>0) printf \"%d\", (c*100)/m; else print 0 }'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let v = parseInt(text.trim())
                osdRoot.percent = isNaN(v) ? 0 : v
                osdRoot.muted = false
                osdRoot.showOsd()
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
                osdRoot.showOsd()
            }
        }
    }

    Process {
        id: capsProbe
        command: [
            "sh", "-c",
            "sleep 0.04; cat /sys/class/leds/input*::capslock/brightness 2>/dev/null | grep -q 1 && echo 1 || echo 0"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                osdRoot.capsOn = (text.trim() === "1")
                osdRoot.showOsd()
            }
        }
    }

    PanelWindow {
        id: osdWin
        visible: osdRoot.isOpen || closeAnim.running
        color: "transparent"

        anchors {
            bottom: true
        }
        margins {
            bottom: 56
        }

        implicitWidth: 260
        implicitHeight: 52

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        Rectangle {
            id: pill
            anchors.fill: parent
            radius: 15
            color: "#f2242933"
            border.width: 1.5
            border.color: {
                if (osdRoot.kind === "brightness" || osdRoot.kind === "kbd") return "#ebcb8b"
                if (osdRoot.kind === "media") return "#b48ead"
                if (osdRoot.kind === "capslock") return osdRoot.capsOn ? "#a3be8c" : "#4c566a"
                return osdRoot.muted ? "#bf616a" : "#88c0d0"
            }

            opacity: 0.0
            scale: 0.94

            ParallelAnimation {
                id: openAnim
                NumberAnimation { target: pill; property: "opacity"; from: 0.0; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
                NumberAnimation { target: pill; property: "scale"; from: 0.94; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
            }

            ParallelAnimation {
                id: closeAnim
                NumberAnimation { target: pill; property: "opacity"; to: 0.0; duration: 150; easing.type: Easing.InCubic }
                NumberAnimation { target: pill; property: "scale"; to: 0.94; duration: 150; easing.type: Easing.InCubic }
                onFinished: osdRoot.isOpen = false
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Text {
                    text: {
                        if (osdRoot.kind === "brightness") return "󰃠"
                        if (osdRoot.kind === "kbd") return "󰌌"
                        if (osdRoot.kind === "media") return osdRoot.mediaIcon
                        if (osdRoot.kind === "capslock") return osdRoot.capsOn ? "󰪛" : "󰌾"
                        if (osdRoot.kind === "mic") return osdRoot.muted ? "󰍭" : "󰍬"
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

                // Slider bar for Volume, Mic, Brightness & Keyboard Backlight
                Rectangle {
                    Layout.fillWidth: true
                    height: 8
                    radius: 4
                    color: "#3b4252"
                    visible: osdRoot.kind === "volume" || osdRoot.kind === "mic" || osdRoot.kind === "brightness" || osdRoot.kind === "kbd"

                    Rectangle {
                        width: parent.width * (Math.min(100, Math.max(0, osdRoot.percent)) / 100)
                        height: parent.height
                        radius: 4
                        color: {
                            if (osdRoot.kind === "brightness" || osdRoot.kind === "kbd") return "#ebcb8b"
                            return osdRoot.muted ? "#bf616a" : "#88c0d0"
                        }
                        Behavior on width { NumberAnimation { duration: 70 } }
                    }
                }

                // Text label for Media & Caps Lock
                Text {
                    Layout.fillWidth: true
                    visible: osdRoot.kind === "media" || osdRoot.kind === "capslock"
                    text: osdRoot.kind === "media"
                          ? osdRoot.mediaText
                          : (osdRoot.capsOn ? "Caps Lock On" : "Caps Lock Off")
                    color: "#eceff4"
                    font.family: osdRoot.appFont
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                }

                // Right-side value label
                Text {
                    Layout.preferredWidth: 42
                    horizontalAlignment: Text.AlignRight
                    visible: osdRoot.kind === "volume" || osdRoot.kind === "mic" || osdRoot.kind === "brightness" || osdRoot.kind === "kbd"
                    text: {
                        if (osdRoot.kind === "kbd") {
                            return osdRoot.kbdLevel === 0 ? "Off" : (osdRoot.kbdLevel === 1 ? "Low" : "High")
                        }
                        return osdRoot.muted ? "Mute" : (osdRoot.percent + "%")
                    }
                    color: (osdRoot.kind !== "kbd" && osdRoot.muted) ? "#bf616a" : "#eceff4"
                    font.family: osdRoot.appFont
                    font.pixelSize: 12
                    font.bold: true
                }
            }
        }
    }
}
