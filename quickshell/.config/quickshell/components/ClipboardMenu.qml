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
    property string pinFile: Quickshell.env("HOME") + "/.local/share/quickshell/clipboard-pins.json"

    // Nord palette
    readonly property color bg: "#2e3440"
    readonly property color surface: "#3b4252"
    readonly property color surfaceHover: "#434c5e"
    readonly property color border: "#4c566a"
    readonly property color fg: "#eceff4"
    readonly property color fgMuted: "#d8dee9"
    readonly property color accent: "#88c0d0"
    readonly property color pinColor: "#ebcb8b"
    readonly property color danger: "#bf616a"

    property var rawEntries: []
    property var pinnedItems: []
    property var filteredEntries: []
    property var deleteQueue: []
    property var pendingDeletes: []
    property int selectedIndex: 0
    property string searchQuery: ""
    property string statusMessage: ""

    anchors {
        top: true
        right: true
    }
    margins {
        top: 0
        right: 5
    }
    implicitWidth: 354
    implicitHeight: 446
    color: "transparent"
    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    function open() {
        searchQuery = ""
        searchInput.text = ""
        selectedIndex = 0
        statusMessage = ""
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        loadPins()
        refreshHistory()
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

    function loadPins() {
        pinReadProc.running = false
        pinReadProc.running = true
    }

    function savePins() {
        let payload = JSON.stringify(root.pinnedItems)
        pinWriteProc.running = false
        pinWriteProc.command = [
            "sh", "-c",
            `mkdir -p "$(dirname "${root.pinFile}")" && printf '%s\n' "$1" > "${root.pinFile}"`,
            "sh", payload
        ]
        pinWriteProc.running = true
    }

    function refreshHistory() {
        historyProc.running = false
        historyProc.running = true
    }

    function rebuildList() {
        let q = searchQuery.trim().toLowerCase()
        let merged = []

        for (let i = 0; i < pinnedItems.length; i++) {
            merged.push({
                id: "pin:" + i,
                text: pinnedItems[i],
                pinned: true,
                isImage: false,
                isLive: false
            })
        }
        for (let i = 0; i < rawEntries.length; i++) {
            let line = rawEntries[i]
            let isLive = line.startsWith("LIVE\t")
            let clean = isLive ? line.slice(5) : line
            let stripped = isLive ? line.slice(5) : line.replace(/^\s*\d+\t/, "")
            let skip = pendingDeletes.indexOf(line) !== -1
            if (!skip && pendingDeletes.length > 0) {
                for (let p = 0; p < pendingDeletes.length; p++) {
                    let pl = pendingDeletes[p]
                    let pc = pl.startsWith("LIVE\t") ? pl.slice(5) : pl.replace(/^\s*\d+\t/, "")
                    if (pc === stripped) {
                        skip = true
                        break
                    }
                }
            }
            if (skip) continue
            if (pinnedItems.indexOf(clean) !== -1) continue
            let isImg = /^\s*\d+\s*\[\[.*binary data.*\]\]/i.test(line)
            merged.push({
                id: line,
                text: line,
                pinned: false,
                isImage: isImg,
                isLive: isLive
            })
        }

        if (q.length > 0) {
            merged = merged.filter(item => item.text.toLowerCase().indexOf(q) !== -1)
        }

        filteredEntries = merged
        if (selectedIndex >= filteredEntries.length) {
            selectedIndex = Math.max(0, filteredEntries.length - 1)
        }
    }

    function pasteEntry(idx) {
        if (idx < 0 || idx >= filteredEntries.length) return
        let item = filteredEntries[idx]
        statusMessage = "Pasting..."

        if (item.pinned) {
            pasteProc.command = [
                "sh", "-c",
                `printf '%s' "$1" | wl-copy && sleep 0.08 && wtype -M ctrl -k v -m ctrl 2>/dev/null || true`,
                "sh", item.text
            ]
        } else if (item.isLive) {
            pasteProc.command = [
                "sh", "-c",
                `printf '%s' "$1" | wl-copy && sleep 0.08 && wtype -M ctrl -k v -m ctrl 2>/dev/null || true`,
                "sh", item.text.slice(5)
            ]
        } else {
            pasteProc.command = [
                "sh", "-c",
                `printf '%s\n' "$1" | cliphist decode | wl-copy && sleep 0.08 && wtype -M ctrl -k v -m ctrl 2>/dev/null || true`,
                "sh", item.text
            ]
        }
        pasteProc.running = false
        pasteProc.running = true
        close()
    }

    function togglePin(idx) {
        if (idx < 0 || idx >= filteredEntries.length) return
        let item = filteredEntries[idx]
        if (item.pinned) {
            pinnedItems = pinnedItems.filter(x => x !== item.text)
            statusMessage = "Unpinned"
        } else {
            let clean = item.isLive ? item.text.slice(5) : item.text.replace(/^\s*\d+\t/, "")
            if (pinnedItems.indexOf(clean) === -1) {
                pinnedItems = [clean].concat(pinnedItems)
            }
            statusMessage = "Pinned"
        }
        savePins()
        rebuildList()
    }

    function runNextDelete() {
        if (deleteQueue.length === 0) {
            if (root.isOpen) refreshHistory()
            return
        }
        let line = deleteQueue.shift()
        deleteProc.currentLine = line
        deleteProc.command = [
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete",
            "sh", line
        ]
        deleteProc.running = false
        deleteProc.running = true
    }

    function deleteEntry(idx) {
        if (idx < 0 || idx >= filteredEntries.length) return
        let item = filteredEntries[idx]
        let decoded = item.isLive ? item.text.slice(5) : item.text.replace(/^\s*\d+\t/, "")
        let toQueue = []

        if (item.pinned) {
            pinnedItems = pinnedItems.filter(x => x !== item.text)
            savePins()
        }
        if (item.isLive) {
            liveClearProc.running = false
            liveClearProc.running = true
        }
        for (let i = 0; i < rawEntries.length; i++) {
            let line = rawEntries[i]
            if (line.startsWith("LIVE\t")) continue
            let stripped = line.replace(/^\s*\d+\t/, "")
            if (stripped === decoded && toQueue.indexOf(line) === -1) {
                toQueue.push(line)
            }
        }
        if (!item.pinned && !item.isLive && !item.text.startsWith("LIVE\t")) {
            if (toQueue.indexOf(item.text) === -1) toQueue.push(item.text)
        }

        let newPending = pendingDeletes.slice()
        for (let j = 0; j < toQueue.length; j++) {
            let ql = toQueue[j]
            deleteQueue.push(ql)
            if (newPending.indexOf(ql) === -1) newPending.push(ql)
        }
        pendingDeletes = newPending
        rawEntries = rawEntries.filter(x => toQueue.indexOf(x) === -1 && x !== item.text)
        rebuildList()
        statusMessage = "Deleted"
        if (deleteQueue.length > 0 && !deleteProc.running) runNextDelete()
    }

    function clearAll() {
        deleteProc.running = false
        deleteQueue = []
        pendingDeletes = []
        pinnedItems = []
        savePins()
        rawEntries = []
        rebuildList()
        statusMessage = "Cleared"
        clearProc.command = [
            "sh", "-c",
            `command -v cliphist >/dev/null 2>&1 && cliphist wipe >/dev/null 2>&1 || true; wl-copy --clear >/dev/null 2>&1 || true; printf "[]\\n" > "$1"`,
            "sh", root.pinFile
        ]
        clearProc.running = false
        clearProc.running = true
    }

    function openTarget(idx) {
        if (idx < 0 || idx >= filteredEntries.length) return
        let item = filteredEntries[idx]
        let id = ""
        let m = item.text.match(/^\s*(\d+)\t/)
        if (!item.pinned && !item.isLive && m) id = m[1]
        let content = item.isLive ? item.text.slice(5) : item.text.replace(/^\s*\d+\t/, "")
        let isImg = item.isImage && !item.pinned && id.length > 0 ? "1" : "0"
        let script = `
dir="/tmp/quickshell-clips"
mkdir -p "$dir"
id="$1"
content="$2"
isimg="$3"
if [ "$isimg" = "1" ] && [ -n "$id" ]; then
    tmp="$dir/clip-$id"
    cliphist decode "$id" > "$tmp" 2>/dev/null || exit 0
    mime=$(file -b --mime-type "$tmp" 2>/dev/null || true)
    case "$mime" in
        image/png) ext="png" ;;
        image/jpeg) ext="jpg" ;;
        image/gif) ext="gif" ;;
        image/webp) ext="webp" ;;
        image/bmp|image/x-ms-bmp) ext="bmp" ;;
        image/tiff) ext="tiff" ;;
        image/svg+xml) ext="svg" ;;
        *) ext="img" ;;
    esac
    final="$dir/clip-$id.$ext"
    mv -f "$tmp" "$final"
    if command -v setsid >/dev/null 2>&1; then
        setsid nohup zathura "$final" >/dev/null 2>&1 &
    else
        nohup zathura "$final" >/dev/null 2>&1 &
    fi
    exit 0
fi
if [ -n "$id" ]; then
    decoded=$(cliphist decode "$id" 2>/dev/null || true)
    if [ -n "$decoded" ]; then content="$decoded"; fi
fi
if [ -e "$content" ]; then
    if command -v setsid >/dev/null 2>&1; then
        setsid nohup xdg-open "$content" >/dev/null 2>&1 &
    else
        nohup xdg-open "$content" >/dev/null 2>&1 &
    fi
    exit 0
fi
if ! printf '%s' "$content" | grep -q '[[:space:]]' && printf '%s' "$content" | grep -qE '^https?://[^[:space:]]+$'; then
    if command -v setsid >/dev/null 2>&1; then
        setsid nohup xdg-open "$content" >/dev/null 2>&1 &
    else
        nohup xdg-open "$content" >/dev/null 2>&1 &
    fi
    exit 0
fi
out="$dir/clip-\${id:-$(date +%s)}.txt"
printf '%s' "$content" > "$out"
if command -v setsid >/dev/null 2>&1; then
    setsid nohup xdg-open "$out" >/dev/null 2>&1 &
else
    nohup xdg-open "$out" >/dev/null 2>&1 &
fi
`
        openProc.command = ["sh", "-c", script, "sh", id, content, isImg]
        openProc.running = false
        openProc.running = true
        close()
    }

    Timer {
        id: focusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (root.isOpen) {
                searchInput.forceActiveFocus()
            }
        }
    }

    Process {
        id: pinReadProc
        running: false
        command: ["sh", "-c", `cat "${root.pinFile}" 2>/dev/null || echo "[]"`]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let parsed = JSON.parse(text.trim() || "[]")
                    root.pinnedItems = Array.isArray(parsed) ? parsed : []
                } catch (e) {
                    root.pinnedItems = []
                }
                root.rebuildList()
            }
        }
    }

    Process { id: pinWriteProc; running: false }

    Process {
        id: historyProc
        running: false
        command: [
            "sh", "-c",
            `if command -v cliphist >/dev/null 2>&1; then
                cliphist list 2>/dev/null | head -n 40
                exit 0
            else
                live=$(wl-paste --no-newline 2>/dev/null | head -c 400 | tr '\n' ' ')
                [ -n "$live" ] && printf 'LIVE\t%s\n' "$live"
            fi`
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.split("\n").map(l => l.replace(/\s+$/, "")).filter(l => l.length > 0)
                root.rawEntries = lines
                root.rebuildList()
            }
        }
    }

    Process {
        id: deleteProc
        running: false
        property string currentLine: ""
        onExited: {
            root.pendingDeletes = root.pendingDeletes.filter(x => x !== deleteProc.currentLine)
            root.runNextDelete()
        }
    }
    Process { id: pasteProc; running: false }
    Process { id: openProc; running: false }
    Process {
        id: clearProc
        running: false
        onExited: {
            if (root.isOpen) root.refreshHistory()
        }
    }
    Process {
        id: liveClearProc
        running: false
        command: ["sh", "-c", "wl-copy --clear >/dev/null 2>&1 || true"]
    }

    IpcHandler {
        target: "clipboardMenu"
        function toggle(): void { root.toggle() }
        function open(): void { root.open() }
        function close(): void { root.close() }
        function clear(): void { root.clearAll() }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 140; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
        onFinished: {
            if (root.isOpen) searchInput.forceActiveFocus()
        }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: card; property: "opacity"; to: 0.0; duration: 110; easing.type: Easing.InCubic }
        NumberAnimation { target: card; property: "scale"; to: 0.96; duration: 110; easing.type: Easing.InCubic }
        onFinished: root.isOpen = false
    }

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.topMargin: 16
        anchors.rightMargin: 2
        anchors.bottomMargin: 50
        anchors.leftMargin: 34
        radius: 12
        color: "transparent"
        border.width: 0
        clip: false
        opacity: 0.0
        scale: 0.96
        transformOrigin: Item.TopRight

        MergedCardBg { side: "right"; radius: 12; fillet: 12; wallOverlap: 3; color: "#2e3440" }

        CardShadow { radius: 12; blur: 24; offsetY: 8; bleedLeft: 34; bleedTop: 9; bleedRight: 0; bleedBottom: 36 }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "󰅌 Stash"
                    color: root.fg
                    font.family: root.appFont
                    font.pixelSize: 13
                    font.bold: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 42
                    height: 20
                    radius: 5
                    color: clearM.containsMouse ? root.danger : root.surface
                    Text {
                        anchors.centerIn: parent
                        text: "Clear"
                        color: clearM.containsMouse ? "#242933" : root.fgMuted
                        font.family: root.appFont
                        font.pixelSize: 9
                        font.bold: true
                    }
                    MouseArea {
                        id: clearM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clearAll()
                    }
                }

                Rectangle {
                    width: 20
                    height: 20
                    radius: 5
                    color: closeM.containsMouse ? root.danger : root.surface
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: closeM.containsMouse ? "#242933" : root.fgMuted
                        font.family: root.appFont
                        font.pixelSize: 9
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

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: 7
                color: root.surface
                border.color: searchInput.activeFocus ? root.accent : root.border
                border.width: 1

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.fg
                    font.family: root.appFont
                    font.pixelSize: 11
                    clip: true

                    onTextChanged: {
                        root.searchQuery = text
                        root.selectedIndex = 0
                        root.rebuildList()
                    }

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            root.close()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_J && event.modifiers & Qt.ControlModifier)) {
                            if (root.filteredEntries.length > 0)
                                root.selectedIndex = (root.selectedIndex + 1) % root.filteredEntries.length
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up || (event.key === Qt.Key_K && event.modifiers & Qt.ControlModifier)) {
                            if (root.filteredEntries.length > 0)
                                root.selectedIndex = (root.selectedIndex - 1 + root.filteredEntries.length) % root.filteredEntries.length
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.pasteEntry(root.selectedIndex)
                            event.accepted = true
                        } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                            let idx = event.key - Qt.Key_1
                            if (idx < root.filteredEntries.length) {
                                root.pasteEntry(idx)
                                event.accepted = true
                            }
                        } else if (event.key === Qt.Key_Delete || (event.key === Qt.Key_D && event.modifiers & Qt.ControlModifier)) {
                            root.deleteEntry(root.selectedIndex)
                            event.accepted = true
                        } else if (event.key === Qt.Key_C && event.modifiers & Qt.ControlModifier) {
                            root.clearAll()
                            event.accepted = true
                        } else if (event.key === Qt.Key_P && event.modifiers & Qt.ControlModifier) {
                            root.togglePin(root.selectedIndex)
                            event.accepted = true
                        } else if (event.key === Qt.Key_O && event.modifiers & Qt.ControlModifier) {
                            root.openTarget(root.selectedIndex)
                            event.accepted = true
                        }
                    }

                    Text {
                        text: "Filter • 1-9 paste"
                        color: root.fgMuted
                        opacity: 0.55
                        font.family: root.appFont
                        font.pixelSize: 10
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            ListView {
                id: clipList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: root.filteredEntries
                currentIndex: root.selectedIndex

                delegate: Rectangle {
                    required property int index
                    required property var modelData

                    width: clipList.width
                    height: 40
                    radius: 7
                    color: (root.selectedIndex === index || itemMouse.containsMouse)
                           ? root.surfaceHover
                           : root.surface
                    border.color: root.selectedIndex === index ? root.accent : "transparent"
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                    Image {
                        id: imgPreview
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 20
                        source: modelData.isImage ? ("file:///tmp/quickshell-clips/clip-" + modelData.id.split("\t")[0] + ".png") : ""
                        smooth: true
                    }

                    Rectangle {
                        id: imgPlaceholder
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 20
                        radius: 4
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#393e46" }
                            GradientStop { position: 1; color: "#2e3440" }
                        }
                        visible: !imgPreview.source || imgPreview.source.length === 0
                    }
                            text: index < 9 ? String(index + 1) : "•"
                            color: root.selectedIndex === index ? root.accent : root.fgMuted
                            font.family: root.appFont
                            font.pixelSize: 10
                            font.bold: true
                            Layout.preferredWidth: 14
                        }

                        Text {
                            text: modelData.pinned ? "󰐃" : (modelData.isImage ? "󰋩" : "󰅍")
                            color: modelData.pinned ? root.pinColor : root.fgMuted
                            font.family: root.appFont
                            font.pixelSize: 12
                        }

                        Text {
                            text: (modelData.isLive ? modelData.text.slice(5) : modelData.text.replace(/^\s*\d+\t/, "")).replace(/\s+/g, " ")
                            color: root.fg
                            font.family: root.appFont
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = index
                        onClicked: root.pasteEntry(index)
                    }
                }
            }

            Text {
                text: root.statusMessage || (root.filteredEntries.length === 0 ? "No clips (run wl-paste --watch cliphist store)" : "1-9 paste • ^P pin • ^O open • ^D del • ^C clear")
                color: root.statusMessage ? root.pinColor : root.fgMuted
                font.family: root.appFont
                font.pixelSize: 9
                opacity: root.statusMessage ? 1.0 : 0.75
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
