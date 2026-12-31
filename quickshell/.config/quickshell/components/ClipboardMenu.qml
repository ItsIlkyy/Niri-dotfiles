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
    implicitWidth: 320
    implicitHeight: 410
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

    function deleteEntry(idx) {
        if (idx < 0 || idx >= filteredEntries.length) return
        let item = filteredEntries[idx]
        if (item.pinned) {
            pinnedItems = pinnedItems.filter(x => x !== item.text)
            savePins()
            rebuildList()
            statusMessage = "Removed pin"
            return
        }
        if (!item.isLive) {
            deleteProc.command = [
                "sh", "-c",
                `printf '%s\n' "$1" | cliphist delete`,
                "sh", item.text
            ]
            deleteProc.running = false
            deleteProc.running = true
        }
        rawEntries = rawEntries.filter(x => x !== item.text)
        rebuildList()
        statusMessage = "Deleted"
    }

    function openTarget(idx) {
        if (idx < 0 || idx >= filteredEntries.length) return
        let raw = filteredEntries[idx].text
        raw = raw.startsWith("LIVE\t") ? raw.slice(5) : raw.replace(/^\s*\d+\t/, "")
        raw = raw.trim()
        openProc.command = [
            "sh", "-c",
            `target="$1"; if [ -e "$target" ] || echo "$target" | grep -qE '^https?://'; then xdg-open "$target" >/dev/null 2>&1 & fi`,
            "sh", raw
        ]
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
                out=$(cliphist list 2>/dev/null | head -n 40)
                if [ -n "$out" ]; then
                    printf '%s\n' "$out"
                    exit 0
                fi
            fi
            live=$(wl-paste --no-newline 2>/dev/null | head -c 400 | tr '\n' ' ')
            [ -n "$live" ] && printf 'LIVE\t%s\n' "$live"`
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.split("\n").map(l => l.trimEnd()).filter(l => l.length > 0)
                root.rawEntries = lines
                root.rebuildList()
            }
        }
    }

    Process { id: pasteProc; running: false }
    Process { id: deleteProc; running: false }
    Process { id: openProc; running: false }

    IpcHandler {
        target: "clipboardMenu"
        function toggle(): void { root.toggle() }
        function open(): void { root.open() }
        function close(): void { root.close() }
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
        id: shadow
        x: 4
        y: 4
        width: parent.width - 8
        height: parent.height - 22
        radius: 15
        color: "#00000066"
    }

    Rectangle {
        id: card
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
                text: root.statusMessage || (root.filteredEntries.length === 0 ? "No clips (run wl-paste --watch cliphist store)" : "1-9 paste • ^P pin • ^O open • ^D del")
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
