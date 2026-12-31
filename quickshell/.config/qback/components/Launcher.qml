import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: launcherWindow

    property string appFont: "FiraCode Nerd Font"
    property bool isOpen: false
    property bool editMode: false
    property int activeTab: 0 // 0: Apps, 1: Files, 2: System, 3: Hidden
    readonly property var tabs: ["Apps", "Files", "System", "Hidden"]
    property var fileResults: []
    property var hiddenApps: []
    property var runHistory: []

    readonly property string hiddenFilePath: Quickshell.env("HOME") + "/.config/quickshell/state/hidden_apps.txt"
    readonly property bool isCommandMode: searchInput.text.trim().startsWith(">")

    readonly property var systemEntries: [
        { name: "Lock Screen", desc: "Lock the current Wayland session", glyph: "󰌾", accent: "#88c0d0", cmd: ["qs", "ipc", "call", "lockscreen", "lock"] },
        { name: "Reload Quickshell", desc: "Restart Quickshell shell components", glyph: "󰑓", accent: "#a3be8c", cmd: ["sh", "-c", "pkill -x quickshell; nohup quickshell >/dev/null 2>&1 &"] },
        { name: "Reload Niri Config", desc: "Apply changes in ~/.config/niri/config.kdl", glyph: "󱓞", accent: "#88c0d0", cmd: ["niri", "msg", "action", "load-config-file"] },
        { name: "Tuned: Powersave", desc: "Switch power profile to battery-saving mode", glyph: "󰌪", accent: "#a3be8c", cmd: ["tuned-adm", "profile", "powersave"] },
        { name: "Tuned: Balanced", desc: "Switch power profile to balanced performance", glyph: "󰗑", accent: "#81a1c1", cmd: ["tuned-adm", "profile", "balanced"] },
        { name: "Tuned: Throughput", desc: "Switch power profile to throughput-performance", glyph: "󱐋", accent: "#ebcb8b", cmd: ["tuned-adm", "profile", "throughput-performance"] },
        { name: "Suspend", desc: "Put the ThinkPad into low-power sleep state", glyph: "󰤄", accent: "#b48ead", cmd: ["systemctl", "suspend"] },
        { name: "Reboot", desc: "Restart Arch Linux", glyph: "󰜉", accent: "#d08770", cmd: ["systemctl", "reboot"] },
        { name: "Shutdown", desc: "Power off the system completely", glyph: "󰐥", accent: "#bf616a", cmd: ["systemctl", "poweroff"] }
    ]

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"

    // Stay mapped until closeAnim finishes
    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function visibleTabCount() {
        return editMode ? tabs.length : tabs.length - 1
    }

    function switchTab(delta) {
        let count = visibleTabCount()
        activeTab = (activeTab + delta + count) % count
        resultList.currentIndex = 0
        if (activeTab === 1 && !isCommandMode) {
            fileSearchDebounce.restart()
        } else {
            rebuildModel()
        }
        searchInput.forceActiveFocus()
    }

    function toggleEditMode() {
        editMode = !editMode
        if (!editMode && activeTab === 3) {
            activeTab = 0
            rebuildModel()
        }
        searchInput.forceActiveFocus()
    }

    function moveSelection(delta) {
        let count = resultList.count
        if (count <= 0) return
        let next = resultList.currentIndex + delta
        if (next < 0) next = count - 1
        else if (next >= count) next = 0
        resultList.currentIndex = next
        resultList.positionViewAtIndex(next, ListView.Contain)
    }

    function toggleHideSelected() {
        if (!editMode || resultList.currentIndex < 0) return
        let item = resultList.model[resultList.currentIndex]
        if (!item) return
        if (item.isHiddenItem) unhideApp(item.appId)
        else if (item.canHide) hideApp(item.appId)
    }

    function appKey(app) {
        return app.id || app.name
    }

    function isAppHidden(app) {
        return hiddenApps.indexOf(appKey(app)) !== -1
    }

    function saveHiddenApps() {
        let content = hiddenApps.join("\n")
        saveHiddenProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"",
            "--", hiddenFilePath, content
        ]
        saveHiddenProc.running = false
        saveHiddenProc.running = true
    }

    function hideApp(key) {
        if (!key || hiddenApps.indexOf(key) !== -1) return
        let updated = hiddenApps.slice()
        updated.push(key)
        hiddenApps = updated
        saveHiddenApps()
        rebuildModel()
    }

    function unhideApp(key) {
        let updated = hiddenApps.filter(k => k !== key)
        hiddenApps = updated
        saveHiddenApps()
        rebuildModel()
    }

    function recordRunCommand(cmdStr) {
        let updated = runHistory.filter(c => c !== cmdStr)
        updated.unshift(cmdStr)
        if (updated.length > 10) updated.length = 10
        runHistory = updated
    }

    function open() {
        if (isOpen) return
        closeAnim.stop()
        editMode = false
        activeTab = 0
        searchInput.text = ""
        rebuildModel()
        isOpen = true
        openAnim.restart()
        searchInput.forceActiveFocus()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        openAnim.stop()
        closeAnim.restart()
    }

    function toggle() {
        if (isOpen && !closeAnim.running) close()
        else open()
    }

    function rebuildModel() {
        let raw = searchInput.text.trim()
        let q = raw.toLowerCase()
        let items = []

        // Quick "> command / action" mode works from any tab
        if (raw.startsWith(">")) {
            let cmdStr = raw.slice(1).trim()
            let cmdLower = cmdStr.toLowerCase()

            // Matching built-in system actions first
            for (let i = 0; i < systemEntries.length; i++) {
                let sys = systemEntries[i]
                if (cmdStr === "" || sys.name.toLowerCase().includes(cmdLower) || sys.desc.toLowerCase().includes(cmdLower)) {
                    items.push({
                        title: sys.name,
                        subtitle: sys.desc,
                        iconName: "",
                        glyph: sys.glyph,
                        accent: sys.accent || "#ebcb8b",
                        badge: "ACTION",
                        appObj: null,
                        appId: "",
                        canHide: false,
                        isHiddenItem: false,
                        runCmd: "",
                        cmd: sys.cmd
                    })
                }
            }

            // Custom shell execution option
            if (cmdStr.length > 0) {
                items.push({
                    title: cmdStr,
                    subtitle: "Execute shell command",
                    iconName: "",
                    glyph: "󰆍",
                    accent: "#ebcb8b",
                    badge: "SH",
                    appObj: null,
                    appId: "",
                    canHide: false,
                    isHiddenItem: false,
                    runCmd: cmdStr,
                    cmd: ["sh", "-c", cmdStr]
                })
            }

            // Recent shell history
            for (let i = 0; i < runHistory.length; i++) {
                let histCmd = runHistory[i]
                if (histCmd === cmdStr) continue
                if (cmdStr === "" || histCmd.toLowerCase().includes(cmdLower)) {
                    items.push({
                        title: histCmd,
                        subtitle: "Recent shell command",
                        iconName: "",
                        glyph: "󰋚",
                        accent: "#88c0d0",
                        badge: "HIST",
                        appObj: null,
                        appId: "",
                        canHide: false,
                        isHiddenItem: false,
                        runCmd: histCmd,
                        cmd: ["sh", "-c", histCmd]
                    })
                }
            }

            resultList.model = items
            resultList.currentIndex = items.length > 0 ? 0 : -1
            return
        }

        if (activeTab === 0) {
            // Apps (excluding hidden)
            let apps = DesktopEntries.applications.values
            for (let i = 0; i < apps.length; i++) {
                let app = apps[i]
                if (app.noDisplay || isAppHidden(app)) continue
                let desc = app.comment || app.genericName || "Application"
                if (q === "" || app.name.toLowerCase().includes(q) || desc.toLowerCase().includes(q)) {
                    items.push({
                        title: app.name,
                        subtitle: desc,
                        iconName: app.icon || "",
                        glyph: "󰣆",
                        accent: "#88c0d0",
                        badge: "",
                        appObj: app,
                        appId: appKey(app),
                        canHide: true,
                        isHiddenItem: false,
                        runCmd: "",
                        cmd: null
                    })
                }
            }
            items.sort((a, b) => a.title.localeCompare(b.title))
        } else if (activeTab === 1) {
            // Files
            for (let i = 0; i < fileResults.length; i++) {
                let path = fileResults[i]
                let parts = path.split("/")
                let fileName = parts[parts.length - 1]
                items.push({
                    title: fileName,
                    subtitle: path,
                    iconName: "",
                    glyph: "󰈔",
                    accent: "#81a1c1",
                    badge: "",
                    appObj: null,
                    appId: "",
                    canHide: false,
                    isHiddenItem: false,
                    runCmd: "",
                    cmd: ["xdg-open", path]
                })
            }
        } else if (activeTab === 2) {
            // System
            for (let i = 0; i < systemEntries.length; i++) {
                let sys = systemEntries[i]
                if (q === "" || sys.name.toLowerCase().includes(q) || sys.desc.toLowerCase().includes(q)) {
                    items.push({
                        title: sys.name,
                        subtitle: sys.desc,
                        iconName: "",
                        glyph: sys.glyph,
                        accent: sys.accent || "#88c0d0",
                        badge: "",
                        appObj: null,
                        appId: "",
                        canHide: false,
                        isHiddenItem: false,
                        runCmd: "",
                        cmd: sys.cmd
                    })
                }
            }
        } else if (activeTab === 3) {
            // Hidden Apps
            let apps = DesktopEntries.applications.values
            for (let i = 0; i < apps.length; i++) {
                let app = apps[i]
                if (!isAppHidden(app)) continue
                let desc = app.comment || app.genericName || "Hidden application"
                if (q === "" || app.name.toLowerCase().includes(q) || desc.toLowerCase().includes(q)) {
                    items.push({
                        title: app.name,
                        subtitle: "Enter or Ctrl+X to restore • " + desc,
                        iconName: app.icon || "",
                        glyph: "󰈈",
                        accent: "#a3be8c",
                        badge: "HIDDEN",
                        appObj: app,
                        appId: appKey(app),
                        canHide: false,
                        isHiddenItem: true,
                        runCmd: "",
                        cmd: null
                    })
                }
            }
            items.sort((a, b) => a.title.localeCompare(b.title))
        }

        let prevIdx = resultList.currentIndex
        resultList.model = items
        if (items.length === 0) {
            resultList.currentIndex = -1
        } else if (prevIdx >= 0 && prevIdx < items.length) {
            resultList.currentIndex = prevIdx
        } else {
            resultList.currentIndex = 0
        }
    }

    function launchEntry(entry) {
        if (!entry) return
        if (entry.isHiddenItem) {
            unhideApp(entry.appId)
            return
        }
        if (entry.runCmd && entry.runCmd.length > 0) {
            recordRunCommand(entry.runCmd)
        }
        if (entry.appObj) {
            entry.appObj.execute()
        } else if (entry.cmd) {
            Quickshell.execDetached(entry.cmd)
        }
        launcherWindow.close()
    }

    // Load persisted hidden apps on startup
    Process {
        id: loadHiddenProc
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null || true", "--", hiddenFilePath]
        stdout: StdioCollector {
            onStreamFinished: {
                launcherWindow.hiddenApps = text.split("\n").map(s => s.trim()).filter(s => s.length > 0)
                launcherWindow.rebuildModel()
            }
        }
    }

    Process {
        id: saveHiddenProc
    }

    // --- Open Animation ---
    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: backdrop
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 160
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: mainCard
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 160
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: mainCard
            property: "scale"
            from: 0.95
            to: 1.0
            duration: 180
            easing.type: Easing.OutBack
            easing.overshoot: 1.04
        }
        NumberAnimation {
            target: mainCard
            property: "anchors.verticalCenterOffset"
            from: 14
            to: 0
            duration: 180
            easing.type: Easing.OutCubic
        }
        onFinished: searchInput.forceActiveFocus()
    }

    // --- Close Animation ---
    ParallelAnimation {
        id: closeAnim
        NumberAnimation {
            target: backdrop
            property: "opacity"
            to: 0.0
            duration: 130
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: mainCard
            property: "opacity"
            to: 0.0
            duration: 130
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: mainCard
            property: "scale"
            to: 0.95
            duration: 130
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: mainCard
            property: "anchors.verticalCenterOffset"
            to: 12
            duration: 130
            easing.type: Easing.InCubic
        }
        onFinished: launcherWindow.isOpen = false
    }

    // File search process for the "Files" tab
    Process {
        id: fileSearchProc
        property string query: ""
        command: [
            "sh", "-c",
            "find \"$HOME\" -maxdepth 3 -not -path '*/.*' -iname \"*" + query.replace(/"/g, "") + "*\" 2>/dev/null | head -n 30"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.trim().split("\n").filter(l => l.length > 0 && l !== Quickshell.env("HOME"))
                launcherWindow.fileResults = lines
                if (launcherWindow.activeTab === 1 && !launcherWindow.isCommandMode) {
                    launcherWindow.rebuildModel()
                }
            }
        }
    }

    Timer {
        id: fileSearchDebounce
        interval: 160
        repeat: false
        onTriggered: {
            fileSearchProc.query = searchInput.text
            fileSearchProc.running = false
            fileSearchProc.running = true
        }
    }

    // Animated screen dim backdrop
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "#66181c24"
        opacity: 0.0

        MouseArea {
            anchors.fill: parent
            onClicked: launcherWindow.close()
        }
    }

    // --- Main Floating Nord Card ---
    Rectangle {
        id: mainCard
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 0
        width: 550
        height: 576
        radius: 20
        color: "#f4242933"
        border.width: 1.5
        border.color: launcherWindow.isCommandMode
                      ? "#ebcb8b"
                      : (launcherWindow.editMode ? "#a3be8c" : "#4c566a")
        opacity: 0.0
        scale: 0.95

        Behavior on border.color { ColorAnimation { duration: 130 } }

        MouseArea {
            anchors.fill: parent
            onClicked: searchInput.forceActiveFocus()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // --- Search Input Pill ---
            Rectangle {
                Layout.fillWidth: true
                height: 46
                radius: 13
                color: "#2e3440"
                border.width: 1
                border.color: launcherWindow.isCommandMode
                              ? "#ebcb8b"
                              : (searchInput.activeFocus ? "#88c0d0" : "#434c5e")

                Behavior on border.color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: launcherWindow.isCommandMode ? "󰆍" : "󰍉"
                        color: launcherWindow.isCommandMode ? "#ebcb8b" : "#88c0d0"
                        font.family: launcherWindow.appFont
                        font.pixelSize: 17
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: launcherWindow.editMode
                                  ? "Edit Mode: Ctrl+X to hide/unhide, Ctrl+H to exit"
                                  : "Search apps, files, or '> action / cmd'..."
                            color: "#7b88a1"
                            font.family: launcherWindow.appFont
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            width: parent.width
                            visible: searchInput.text.length === 0
                        }

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#eceff4"
                            selectionColor: "#5e81ac"
                            selectedTextColor: "#eceff4"
                            font.family: launcherWindow.appFont
                            font.pixelSize: 14
                            clip: true

                            onTextChanged: {
                                resultList.currentIndex = 0
                                if (launcherWindow.activeTab === 1 && !launcherWindow.isCommandMode) {
                                    fileSearchDebounce.restart()
                                } else {
                                    launcherWindow.rebuildModel()
                                }
                            }

                            Keys.onEscapePressed: launcherWindow.close()

                            Keys.onDownPressed: event => {
                                launcherWindow.moveSelection(1)
                                event.accepted = true
                            }

                            Keys.onUpPressed: event => {
                                launcherWindow.moveSelection(-1)
                                event.accepted = true
                            }

                            Keys.onLeftPressed: event => {
                                if (searchInput.cursorPosition === 0) {
                                    launcherWindow.switchTab(-1)
                                    event.accepted = true
                                } else {
                                    event.accepted = false
                                }
                            }

                            Keys.onRightPressed: event => {
                                if (searchInput.cursorPosition === searchInput.text.length) {
                                    launcherWindow.switchTab(1)
                                    event.accepted = true
                                } else {
                                    event.accepted = false
                                }
                            }

                            Keys.onTabPressed: event => {
                                launcherWindow.switchTab(1)
                                event.accepted = true
                            }

                            Keys.onBacktabPressed: event => {
                                launcherWindow.switchTab(-1)
                                event.accepted = true
                            }

                            Keys.onPressed: event => {
                                if (event.modifiers & Qt.ControlModifier) {
                                    if (event.key === Qt.Key_H) {
                                        launcherWindow.toggleEditMode()
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_N || event.key === Qt.Key_J) {
                                        launcherWindow.moveSelection(1)
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_P || event.key === Qt.Key_K) {
                                        launcherWindow.moveSelection(-1)
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_X) {
                                        launcherWindow.toggleHideSelected()
                                        event.accepted = true
                                    }
                                } else if (event.key === Qt.Key_Delete && launcherWindow.editMode && searchInput.text.length === 0) {
                                    launcherWindow.toggleHideSelected()
                                    event.accepted = true
                                }
                            }

                            Keys.onReturnPressed: event => {
                                if (resultList.currentIndex >= 0 && resultList.model[resultList.currentIndex]) {
                                    launcherWindow.launchEntry(resultList.model[resultList.currentIndex])
                                }
                                event.accepted = true
                            }
                        }
                    }

                    // Mode badge indicator
                    Rectangle {
                        height: 22
                        width: modeBadgeText.implicitWidth + 14
                        radius: 6
                        color: "#3b4252"
                        border.width: 1
                        border.color: launcherWindow.isCommandMode ? "#ebcb8b" : "#a3be8c"
                        visible: launcherWindow.isCommandMode || launcherWindow.editMode

                        Text {
                            id: modeBadgeText
                            anchors.centerIn: parent
                            text: launcherWindow.isCommandMode ? "CMD" : "EDIT"
                            color: launcherWindow.isCommandMode ? "#ebcb8b" : "#a3be8c"
                            font.family: launcherWindow.appFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }
            }

            // --- Category Filter Pills + Match Count ---
            RowLayout {
                Layout.fillWidth: true

                Row {
                    spacing: 8

                    Repeater {
                        model: launcherWindow.tabs
                        Rectangle {
                            height: 30
                            width: tabLabel.implicitWidth + 24
                            radius: 10
                            visible: (index !== 3 || launcherWindow.editMode) && !launcherWindow.isCommandMode
                            color: launcherWindow.activeTab === index
                                   ? "#3b4252"
                                   : (tabMouse.containsMouse ? "#353c4a" : "#2e3440")
                            border.width: launcherWindow.activeTab === index ? 1 : 0
                            border.color: "#88c0d0"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Text {
                                id: tabLabel
                                anchors.centerIn: parent
                                text: index === 3 && launcherWindow.hiddenApps.length > 0
                                      ? modelData + " (" + launcherWindow.hiddenApps.length + ")"
                                      : modelData
                                color: launcherWindow.activeTab === index ? "#88c0d0" : "#d8dee9"
                                font.family: launcherWindow.appFont
                                font.pixelSize: 12
                                font.bold: launcherWindow.activeTab === index
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    launcherWindow.activeTab = index
                                    resultList.currentIndex = 0
                                    if (index === 1 && !launcherWindow.isCommandMode) {
                                        fileSearchDebounce.restart()
                                    } else {
                                        launcherWindow.rebuildModel()
                                    }
                                    searchInput.forceActiveFocus()
                                }
                            }
                        }
                    }

                    Text {
                        visible: launcherWindow.isCommandMode
                        height: 30
                        verticalAlignment: Text.AlignVCenter
                        text: "Quick Actions & Shell Runner"
                        color: "#ebcb8b"
                        font.family: launcherWindow.appFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: resultList.count + (resultList.count === 1 ? " item" : " items")
                    color: "#7b88a1"
                    font.family: launcherWindow.appFont
                    font.pixelSize: 11
                }
            }

            // --- Vertical Results List ---
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: resultList
                    anchors.fill: parent
                    clip: true
                    spacing: 5
                    highlightFollowsCurrentItem: true
                    highlightMoveDuration: 80
                    visible: count > 0

                    delegate: Rectangle {
                        id: rowDelegate
                        readonly property bool isSelected: index === resultList.currentIndex
                        readonly property string itemAccent: modelData.accent || "#88c0d0"
                        width: resultList.width
                        height: 56
                        radius: 13
                        color: isSelected ? "#3b4252" : "#2e3440"
                        border.width: isSelected ? 1 : 0
                        border.color: rowDelegate.itemAccent

                        Behavior on color { ColorAnimation { duration: 90 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                width: 36
                                height: 36
                                radius: 10
                                color: "#242933"

                                Image {
                                    id: appIconImg
                                    anchors.centerIn: parent
                                    width: 24
                                    height: 24
                                    source: modelData.iconName !== "" ? Quickshell.iconPath(modelData.iconName, true) : ""
                                    sourceSize.width: 24
                                    sourceSize.height: 24
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !appIconImg.visible
                                    text: modelData.glyph
                                    color: rowDelegate.itemAccent
                                    font.family: launcherWindow.appFont
                                    font.pixelSize: 16
                                }
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: modelData.title
                                    color: rowDelegate.isSelected ? rowDelegate.itemAccent : "#eceff4"
                                    font.family: launcherWindow.appFont
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: modelData.subtitle
                                    color: rowDelegate.isSelected ? "#d8dee9" : "#7b88a1"
                                    font.family: launcherWindow.appFont
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            // Optional category/command pill badge
                            Rectangle {
                                visible: (modelData.badge || "").length > 0 && !launcherWindow.editMode
                                height: 20
                                width: rowBadge.implicitWidth + 12
                                radius: 6
                                color: "#242933"
                                border.width: 1
                                border.color: rowDelegate.itemAccent

                                Text {
                                    id: rowBadge
                                    anchors.centerIn: parent
                                    text: modelData.badge || ""
                                    color: rowDelegate.itemAccent
                                    font.family: launcherWindow.appFont
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }

                            // Hide / Unhide Action Button (only shown in Edit Mode)
                            Rectangle {
                                width: 30
                                height: 30
                                radius: 8
                                visible: launcherWindow.editMode && (modelData.canHide || modelData.isHiddenItem)
                                color: actionBtnMouse.containsMouse ? "#5e81ac" : "#242933"
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.isHiddenItem ? "󰈈" : "󰈉"
                                    color: modelData.isHiddenItem ? "#a3be8c" : "#d8dee9"
                                    font.family: launcherWindow.appFont
                                    font.pixelSize: 15
                                }

                                MouseArea {
                                    id: actionBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.isHiddenItem) launcherWindow.unhideApp(modelData.appId)
                                        else launcherWindow.hideApp(modelData.appId)
                                        searchInput.forceActiveFocus()
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: rowHover
                            anchors.fill: parent
                            anchors.rightMargin: (launcherWindow.editMode && (modelData.canHide || modelData.isHiddenItem)) ? 46 : 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: resultList.currentIndex = index
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton && launcherWindow.editMode && modelData.canHide) {
                                    launcherWindow.hideApp(modelData.appId)
                                    searchInput.forceActiveFocus()
                                } else if (mouse.button === Qt.LeftButton) {
                                    launcherWindow.launchEntry(modelData)
                                }
                            }
                        }
                    }
                }

                // Clean empty state when no results match
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: resultList.count === 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: launcherWindow.activeTab === 3 ? "󰈉" : "󰍉"
                        color: "#4c566a"
                        font.family: launcherWindow.appFont
                        font.pixelSize: 28
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: launcherWindow.activeTab === 3
                              ? "No hidden applications"
                              : "No matching results"
                        color: "#7b88a1"
                        font.family: launcherWindow.appFont
                        font.pixelSize: 12
                    }
                }
            }

            // --- Subtle Keyboard Shortcut Footer ---
            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: 8
                color: "#2e3440"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 12

                    Text {
                        text: "Tab: Switch  •  >: Actions/Cmd  •  Ctrl+H: Edit"
                        color: "#7b88a1"
                        font.family: launcherWindow.appFont
                        font.pixelSize: 10
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "Enter: Launch"
                        color: "#88c0d0"
                        font.family: launcherWindow.appFont
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }
        }
    }
}
