import QtQuick
import QtQuick.Layouts
import Quickshell.Io

FocusScope {
    id: root

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool isActive: false

    // Focus index 0..7 across the 8 metric cards
    property int focusIdx: 0

    // Current metric readouts
    property int cpuPercent: 0
    property int memPercent: 0
    property string memDetail: "0.0 / 0.0 GiB"
    property int tempValue: 0
    property string tempDetail: "0 °C"

    property int diskPercent: 0
    property string diskDetail: "0 / 0 GiB"
    property string uptimeShort: "0m"
    property string loadTriple: "0.00  0.00  0.00"

    property string gpuVendor: "GPU"
    property int gpuPercent: 0
    property string gpuSubtext: "—"

    property string netDownText: "↓ 0 B/s"
    property string netUpText: "↑ 0 B/s"

    readonly property int maxPoints: 45
    property var cpuHistory: []
    property var memHistory: []
    property var tempHistory: []
    property var gpuHistory: []
    property var netHistory: []

    property real prevCpuTotal: 0
    property real prevCpuIdle: 0
    property real prevRxBytes: -1
    property real prevTxBytes: -1
    property double prevNetTime: 0

    function refreshNow() {
        sysPoll.running = false
        sysPoll.running = true
    }

    Keys.onPressed: event => {
        if (event.modifiers & Qt.AltModifier) return
        if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            if (focusIdx <= 2) focusIdx += 1
            else if (focusIdx >= 3 && focusIdx <= 5) focusIdx = (focusIdx === 5) ? 7 : 6
            event.accepted = true
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            if (focusIdx === 1 || focusIdx === 2) focusIdx -= 1
            else if (focusIdx >= 3 && focusIdx <= 5) focusIdx = 2
            else if (focusIdx === 6) focusIdx = 3
            else if (focusIdx === 7) focusIdx = 5
            event.accepted = true
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
            if (focusIdx === 4 || focusIdx === 5) focusIdx -= 1
            else if (focusIdx === 7) focusIdx = 6
            event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
            if (focusIdx === 3 || focusIdx === 4) focusIdx += 1
            else if (focusIdx === 6) focusIdx = 7
            event.accepted = true
        } else if (event.key === Qt.Key_R) {
            refreshNow()
            event.accepted = true
        }
    }

    function pushHistory(arr, val) {
        let next = arr.slice()
        if (next.length === 0) {
            for (let i = 0; i < maxPoints - 1; i++) next.push(val)
        }
        next.push(val)
        if (next.length > maxPoints) next.shift()
        return next
    }

    function formatRate(bytesPerSec) {
        if (bytesPerSec < 1024) return Math.round(bytesPerSec) + " B/s"
        if (bytesPerSec < 1048576) return (bytesPerSec / 1024).toFixed(0) + " KB/s"
        return (bytesPerSec / 1048576).toFixed(1) + " MB/s"
    }

    onIsActiveChanged: {
        if (isActive) refreshNow()
    }

    Timer {
        interval: 1000
        running: root.isActive
        repeat: true
        onTriggered: root.refreshNow()
    }

    Process {
        id: sysPoll
        running: true
        command: [
            "sh", "-c",
            "cpu=$(head -n1 /proc/stat); " +
            "mem=$(awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf \"%d|%.1f / %.1f GiB\", ((t-a)/t)*100, (t-a)/1048576, t/1048576}' /proc/meminfo); " +
            "tmp=$(cat /sys/class/hwmon/hwmon*/temp1_input 2>/dev/null | sort -nr | head -n1 | awk '{printf \"%d\", $1/1000}'); " +
            "[ -z \"$tmp\" ] && tmp=0; " +
            "dsk=$(df -BG / | awk 'NR==2 {gsub(/G/,\"\",$3); gsub(/G/,\"\",$2); gsub(/%/,\"\",$5); printf \"%s|%s / %s GiB\", $5, $3, $2}'); " +
            "up=$(awk '{s=int($1); h=int(s/3600); m=int((s%3600)/60); if(h>0) printf \"%dh %dm\", h, m; else printf \"%dm\", m}' /proc/uptime); " +
            "ld=$(awk '{printf \"%s  %s  %s\", $1, $2, $3}' /proc/loadavg); " +
            "gdev=$(ls -d /sys/class/drm/card*/device 2>/dev/null | head -n1); " +
            "gven='GPU'; gpct=0; gsub='Integrated'; " +
            "if [ -n \"$gdev\" ]; then " +
            "  vid=$(cat \"$gdev/vendor\" 2>/dev/null); " +
            "  [ \"$vid\" = '0x1002' ] && gven='AMD'; " +
            "  [ \"$vid\" = '0x8086' ] && gven='Intel'; " +
            "  [ \"$vid\" = '0x10de' ] && gven='NVIDIA'; " +
            "  if [ -r \"$gdev/gpu_busy_percent\" ]; then gpct=$(cat \"$gdev/gpu_busy_percent\" 2>/dev/null || echo 0); fi; " +
            "  gclk=$(cat \"$gdev/hwmon/hwmon\"*/freq1_input 2>/dev/null | head -n1); " +
            "  if [ -n \"$gclk\" ] && [ \"$gclk\" -gt 0 ] 2>/dev/null; then " +
            "    gsub=$(awk -v f=\"$gclk\" 'BEGIN { printf \"%.0f MHz\", f/1e6 }'); " +
            "  elif [ -r \"$gdev/pp_dpm_sclk\" ]; then " +
            "    gsub=$(awk '/\\*/ {print $2}' \"$gdev/pp_dpm_sclk\" 2>/dev/null | head -n1); " +
            "  fi; " +
            "fi; " +
            "net=$(awk 'NR>2 && $1 !~ /^lo:/ {rx+=$2; tx+=$10} END {printf \"%.0f|%.0f\", rx, tx}' /proc/net/dev); " +
            "printf '%s\\n%s\\n%s\\n%s\\n%s\\n%s\\n%s|%s|%s\\n%s\\n' \"$cpu\" \"$mem\" \"$tmp\" \"$dsk\" \"$up\" \"$ld\" \"$gven\" \"$gpct\" \"$gsub\" \"$net\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.trim().split("\n")
                if (lines.length < 8) return

                let cpuParts = lines[0].trim().split(/\s+/)
                if (cpuParts.length >= 5) {
                    let user = parseFloat(cpuParts[1]) || 0
                    let nice = parseFloat(cpuParts[2]) || 0
                    let sys  = parseFloat(cpuParts[3]) || 0
                    let idle = parseFloat(cpuParts[4]) || 0
                    let iow  = parseFloat(cpuParts[5]) || 0
                    let irq  = parseFloat(cpuParts[6]) || 0
                    let sirq = parseFloat(cpuParts[7]) || 0
                    let total = user + nice + sys + idle + iow + irq + sirq
                    let idleAll = idle + iow

                    if (root.prevCpuTotal > 0 && total > root.prevCpuTotal) {
                        let dTotal = total - root.prevCpuTotal
                        let dIdle = idleAll - root.prevCpuIdle
                        root.cpuPercent = Math.min(100, Math.max(0, Math.round(((dTotal - dIdle) / dTotal) * 100)))
                    }
                    root.prevCpuTotal = total
                    root.prevCpuIdle = idleAll
                    root.cpuHistory = root.pushHistory(root.cpuHistory, root.cpuPercent)
                }

                let m = lines[1].split("|")
                if (m.length >= 2) {
                    root.memPercent = parseInt(m[0]) || 0
                    root.memDetail = m[1]
                    root.memHistory = root.pushHistory(root.memHistory, root.memPercent)
                }

                let t = parseInt(lines[2]) || 0
                root.tempValue = t
                root.tempDetail = t + " °C"
                let tempNorm = Math.min(100, Math.max(0, ((t - 20) / 80.0) * 100))
                root.tempHistory = root.pushHistory(root.tempHistory, tempNorm)

                let d = lines[3].split("|")
                if (d.length >= 2) {
                    root.diskPercent = parseInt(d[0]) || 0
                    root.diskDetail = d[1]
                }

                root.uptimeShort = lines[4]
                root.loadTriple = lines[5]

                let g = lines[6].split("|")
                if (g.length >= 3) {
                    root.gpuVendor = g[0]
                    root.gpuPercent = Math.min(100, Math.max(0, parseInt(g[1]) || 0))
                    root.gpuSubtext = g[2] || "Active"
                    root.gpuHistory = root.pushHistory(root.gpuHistory, root.gpuPercent)
                }

                let n = lines[7].split("|")
                if (n.length >= 2) {
                    let rx = parseFloat(n[0]) || 0
                    let tx = parseFloat(n[1]) || 0
                    let nowMs = Date.now()
                    if (root.prevRxBytes >= 0 && nowMs > root.prevNetTime) {
                        let dt = (nowMs - root.prevNetTime) / 1000.0
                        let rxRate = Math.max(0, (rx - root.prevRxBytes) / dt)
                        let txRate = Math.max(0, (tx - root.prevTxBytes) / dt)
                        root.netDownText = "↓ " + root.formatRate(rxRate)
                        root.netUpText = "↑ " + root.formatRate(txRate)
                        let totalRate = rxRate + txRate
                        let scaled = totalRate <= 0 ? 2 : Math.min(100, Math.max(6, Math.log10(totalRate + 1) * 15))
                        root.netHistory = root.pushHistory(root.netHistory, scaled)
                    } else {
                        root.netHistory = root.pushHistory(root.netHistory, 2)
                    }
                    root.prevRxBytes = rx
                    root.prevTxBytes = tx
                    root.prevNetTime = nowMs
                }
            }
        }
    }

    component Sparkline: Canvas {
        property var points: []
        property color lineColor: "#eceff4"
        property color fillColor: "#26eceff4"

        onPointsChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            let ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (!points || points.length < 2 || width <= 0 || height <= 0) return

            let stepX = width / (points.length - 1)
            let padTop = 4
            let drawH = height - padTop

            ctx.beginPath()
            ctx.moveTo(0, height)
            for (let i = 0; i < points.length; i++) {
                let x = i * stepX
                let ratio = Math.min(100, Math.max(0, points[i])) / 100.0
                let y = padTop + drawH * (1.0 - ratio)
                ctx.lineTo(x, y)
            }
            ctx.lineTo(width, height)
            ctx.closePath()
            ctx.fillStyle = fillColor
            ctx.fill()

            ctx.beginPath()
            for (let j = 0; j < points.length; j++) {
                let px = j * stepX
                let pratio = Math.min(100, Math.max(0, points[j])) / 100.0
                let py = padTop + drawH * (1.0 - pratio)
                if (j === 0) ctx.moveTo(px, py)
                else ctx.lineTo(px, py)
            }
            ctx.strokeStyle = lineColor
            ctx.lineWidth = 1.6
            ctx.lineJoin = "round"
            ctx.stroke()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // 0. CPU SPARKLINE CARD
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 84
            Layout.maximumHeight: 84
            radius: 13
            color: "#3b4252"
            border.width: root.focusIdx === 0 ? 2 : 1
            border.color: root.focusIdx === 0 ? "#88c0d0" : "#434c5e"
            clip: true

            Sparkline {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 44
                points: root.cpuHistory
                lineColor: "#88c0d0"
                fillColor: "#2888c0d0"
            }

            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8

                Text { text: "󰓅"; color: "#88c0d0"; font.family: root.appFont; font.pixelSize: 15 }
                Text { text: "CPU"; color: "#d8dee9"; font.family: root.appFont; font.pixelSize: 13 }
                Item { Layout.fillWidth: true }
                Text { text: root.cpuPercent + "%"; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 14; font.bold: true }
            }
        }

        // 1. MEMORY SPARKLINE CARD
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 84
            Layout.maximumHeight: 84
            radius: 13
            color: "#3b4252"
            border.width: root.focusIdx === 1 ? 2 : 1
            border.color: root.focusIdx === 1 ? "#a3be8c" : "#434c5e"
            clip: true

            Sparkline {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 44
                points: root.memHistory
                lineColor: "#a3be8c"
                fillColor: "#28a3be8c"
            }

            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8

                Text { text: "󰍛"; color: "#a3be8c"; font.family: root.appFont; font.pixelSize: 15 }
                Text { text: "Memory"; color: "#d8dee9"; font.family: root.appFont; font.pixelSize: 13 }
                Item { Layout.fillWidth: true }
                Text { text: root.memDetail; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 14; font.bold: true }
            }
        }

        // 2. TEMPERATURE SPARKLINE CARD
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 84
            Layout.maximumHeight: 84
            radius: 13
            color: "#3b4252"
            border.width: root.focusIdx === 2 ? 2 : 1
            border.color: root.focusIdx === 2 ? "#ebcb8b" : "#434c5e"
            clip: true

            Sparkline {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 44
                points: root.tempHistory
                lineColor: "#ebcb8b"
                fillColor: "#28ebcb8b"
            }

            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8

                Text { text: "󰔏"; color: "#ebcb8b"; font.family: root.appFont; font.pixelSize: 15 }
                Text { text: "Temperature"; color: "#d8dee9"; font.family: root.appFont; font.pixelSize: 13 }
                Item { Layout.fillWidth: true }
                Text { text: root.tempDetail; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 14; font.bold: true }
            }
        }

        // 3..5. COMPACT 3-CARD ROW: DISK | UP | LOAD
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 68
            Layout.maximumHeight: 68
            spacing: 10

            // 3. Disk
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 13
                color: "#3b4252"
                border.width: root.focusIdx === 3 ? 2 : 1
                border.color: root.focusIdx === 3 ? "#88c0d0" : "#434c5e"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 4

                    Text { text: "Disk"; color: "#8f9bb3"; font.family: root.appFont; font.pixelSize: 11 }
                    Text { text: root.diskDetail; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 13; font.bold: true }
                    Rectangle {
                        Layout.fillWidth: true
                        height: 3
                        radius: 1.5
                        color: "#242933"

                        Rectangle {
                            height: parent.height
                            width: Math.max(4, parent.width * (root.diskPercent / 100.0))
                            radius: 1.5
                            color: "#eceff4"
                        }
                    }
                }
            }

            // 4. Uptime
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 13
                color: "#3b4252"
                border.width: root.focusIdx === 4 ? 2 : 1
                border.color: root.focusIdx === 4 ? "#88c0d0" : "#434c5e"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 4

                    Text { text: "Up"; color: "#8f9bb3"; font.family: root.appFont; font.pixelSize: 11 }
                    Text { text: root.uptimeShort; color: "#eceff4"; font.family: root.appFont; font.pixelSize: 13; font.bold: true }
                    Item { Layout.fillHeight: true }
                }
            }

            // 5. Load
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 13
                color: "#3b4252"
                border.width: root.focusIdx === 5 ? 2 : 1
                border.color: root.focusIdx === 5 ? "#88c0d0" : "#434c5e"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 4

                    Text { text: "Load"; color: "#8f9bb3"; font.family: root.appFont; font.pixelSize: 11 }
                    Text {
                        text: root.loadTriple
                        color: "#eceff4"
                        font.family: root.appFont
                        font.pixelSize: 13
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }

        // 6..7. BOTTOM 2-CARD ROW: GPU & NETWORK SPARKLINES
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 110
            spacing: 10

            // 6. GPU
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 13
                color: "#3b4252"
                border.width: root.focusIdx === 6 ? 2 : 1
                border.color: root.focusIdx === 6 ? "#b48ead" : "#434c5e"
                clip: true

                Sparkline {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 54
                    points: root.gpuHistory
                    lineColor: "#b48ead"
                    fillColor: "#28b48ead"
                }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text { text: "󰢮"; color: "#b48ead"; font.family: root.appFont; font.pixelSize: 15 }
                        Text { text: "GPU"; color: "#d8dee9"; font.family: root.appFont; font.pixelSize: 13 }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.gpuVendor + "  " + root.gpuPercent + "%"
                            color: "#eceff4"
                            font.family: root.appFont
                            font.pixelSize: 13
                            font.bold: true
                        }
                    }

                    Text {
                        text: root.gpuSubtext
                        color: "#8f9bb3"
                        font.family: root.appFont
                        font.pixelSize: 11
                    }
                }
            }

            // 7. Network
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 13
                color: "#3b4252"
                border.width: root.focusIdx === 7 ? 2 : 1
                border.color: root.focusIdx === 7 ? "#81a1c1" : "#434c5e"
                clip: true

                Sparkline {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 54
                    points: root.netHistory
                    lineColor: "#81a1c1"
                    fillColor: "#2881a1c1"
                }

                RowLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 8

                    Row {
                        Layout.alignment: Qt.AlignTop
                        spacing: 8

                        Text { text: "󰤨"; color: "#81a1c1"; font.family: root.appFont; font.pixelSize: 15 }
                        Text { text: "Network"; color: "#d8dee9"; font.family: root.appFont; font.pixelSize: 13 }
                    }

                    Item { Layout.fillWidth: true }

                    Column {
                        Layout.alignment: Qt.AlignTop
                        spacing: 2

                        Text {
                            anchors.right: parent.right
                            text: root.netDownText
                            color: "#eceff4"
                            font.family: root.appFont
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Text {
                            anchors.right: parent.right
                            text: root.netUpText
                            color: "#8f9bb3"
                            font.family: root.appFont
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
