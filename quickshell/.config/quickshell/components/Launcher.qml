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

    readonly property var systemEntries: [
        { name: "Lock Screen", desc: "Lock the current Wayland session", glyph: "󰌾", cmd: ["qs", "ipc", "call", "lock", "lock"] },
        { name: "Reload Niri Config", desc: "Apply changes in ~/.config/niri/config.kdl", glyph: "󰑓", cmd: ["niri", "msg", "action", "load-config-file"] },
        { name: "Suspend", desc: "Put the laptop into low-power sleep state", glyph: "󰤄", cmd: ["systemctl", "suspend"] },
        { name: "Reboot", desc: "Restart Arch Linux", glyph: "󰜉", cmd: ["systemctl", "reboot"] },
        { name: "Shutdown", desc: "Power off the system completely", glyph: "󰐥", cmd: ["systemctl", "poweroff"] }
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
        if (activeTab === 1 && !searchInput.text.trim().startsWith(">")) {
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

        // Quick "> command" mode works from any tab
        if (raw.startsWith(">")) {
            let cmdStr = raw.slice(1).trim()
            if (cmdStr.length > 0) {
                items.push({
                    title: cmdStr,
                    subtitle: "Run shell command",
                    iconName: "",
                    glyph: "󰆍",
                    appObj: null,
                    appId: "",
                    canHide: false,
                    isHiddenItem: false,
                    runCmd: cmdStr,
                    cmd: ["sh", "-c", cmdStr]
                })
            }
            for (let i = 0; i < runHistory.length; i++) {
                let histCmd = runHistory[i]
                if (histCmd === cmdStr) continue
                if (cmdStr === "" || histCmd.toLowerCase().includes(cmdStr.toLowerCase())) {
                    items.push({
                        title: histCmd,
                        subtitle: "Recent command",
                        iconName: "",
                        glyph: "󰋚",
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
                        subtitle: "Press Enter or Ctrl+X to unhide • " + desc,
                        iconName: app.icon || "",
                        glyph: "󰈈",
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
            duration: 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: mainCard
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: mainCard
            property: "scale"
            from: 0.94
            to: 1.0
            duration: 200
            easing.type: Easing.OutBack
            easing.overshoot: 1.05
        }
        NumberAnimation {
            target: mainCard
            property: "anchors.verticalCenterOffset"
            from: 18
            to: 0
            duration: 200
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
            duration: 140
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: mainCard
            property: "opacity"
            to: 0.0
            duration: 140
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: mainCard
            property: "scale"
            to: 0.94
            duration: 140
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: mainCard
            property: "anchors.verticalCenterOffset"
            to: 14
            duration: 140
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
                if (launcherWindow.activeTab === 1 && !searchInput.text.trim().startsWith(">")) {
                    launcherWindow.rebuildModel()
                }
            }
        }
    }

    Timer {
        id: fileSearchDebounce
        interval: 180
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
        width: 540
        height: 560
        radius: 20
        color: "#f22e3440"
        border.width: 1
        border.color: launcherWindow.editMode ? "#88c0d0" : "#4c566a"
        opacity: 0.0
        scale: 0.94

        Behavior on border.color { ColorAnimation { duration: 140 } }

        // Absorb clicks inside card and keep focus on searchInput
        MouseArea {
            anchors.fill: parent
            onClicked: searchInput.forceActiveFocus()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            // --- Search Input Pill ---
            Rectangle {
                Layout.fillWidth: true
                height: 46
                radius: 12
                color: "#3b4252"
                border.width: 1
                border.color: searchInput.activeFocus ? "#81a1c1" : "#434c5e"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: searchInput.text.trim().startsWith(">") ? "󰆍" : "󰍉"
                        color: "#88c0d0"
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
                                  : "Search apps, files, or '> cmd' to run..."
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
                                if (launcherWindow.activeTab === 1 && !text.trim().startsWith(">")) {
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

                    // Edit mode badge indicator
                    Rectangle {
                        height: 22
                        width: editBadgeText.implicitWidth + 14
                        radius: 6
                        color: "#434c5e"
                        border.width: 1
                        border.color: "#88c0d0"
                        visible: launcherWindow.editMode

                        Text {
                            id: editBadgeText
                            anchors.centerIn: parent
                            text: "EDIT"
                            color: "#88c0d0"
                            font.family: launcherWindow.appFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }
            }

            // --- Category Filter Pills ---
            Row {
                spacing: 8

                Repeater {
                    model: launcherWindow.tabs
                    Rectangle {
                        height: 30
                        width: tabLabel.implicitWidth + 24
                        radius: 10
                        visible: index !== 3 || launcherWindow.editMode
                        color: launcherWindow.activeTab === index
                               ? "#4c566a"
                               : (tabMouse.containsMouse ? "#434c5e" : "#3b4252")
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
                                if (index === 1 && !searchInput.text.trim().startsWith(">")) {
                                    fileSearchDebounce.restart()
                                } else {
                                    launcherWindow.rebuildModel()
                                }
                                searchInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // --- Vertical Results List ---
            ListView {
                id: resultList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 90

                delegate: Rectangle {
                    id: rowDelegate
                    readonly property bool isSelected: index === resultList.currentIndex
                    width: resultList.width
                    height: 56
                    radius: 14
                    color: "transparent"

                    // Highlight pill for active keyboard/mouse selection
                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        visible: rowDelegate.isSelected
                        border.width: 1
                        border.color: "#88c0d0"
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#4c566a" }
                            GradientStop { position: 0.5; color: "#434c5e" }
                            GradientStop { position: 1.0; color: "#4c566a" }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        Item {
                            width: 34
                            height: 34

                            Image {
                                id: appIconImg
                                anchors.fill: parent
                                source: modelData.iconName !== "" ? Quickshell.iconPath(modelData.iconName, true) : ""
                                sourceSize.width: 34
                                sourceSize.height: 34
                                visible: status === Image.Ready
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 9
                                color: "#3b4252"
                                visible: !appIconImg.visible

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.glyph
                                    color: "#88c0d0"
                                    font.family: launcherWindow.appFont
                                    font.pixelSize: 17
                                }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                width: parent.width
                                text: modelData.title
                                color: rowDelegate.isSelected ? "#88c0d0" : "#eceff4"
                                font.family: launcherWindow.appFont
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: modelData.subtitle
                                color: rowDelegate.isSelected ? "#eceff4" : "#8f9bb3"
                                font.family: launcherWindow.appFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        // Hide / Unhide Action Button (only shown in Edit Mode)
                        Rectangle {
                            width: 30
                            height: 30
                            radius: 8
                            visible: launcherWindow.editMode && (modelData.canHide || modelData.isHiddenItem)
                            color: actionBtnMouse.containsMouse ? "#5e81ac" : "#3b4252"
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
        }
    }
}
