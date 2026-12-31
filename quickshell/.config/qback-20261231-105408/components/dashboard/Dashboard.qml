import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import Quickshell.Io

PanelWindow {
    id: dashWindow

    property string appFont: "FiraCode Nerd Font"
    property bool isOpen: false
    property int activeTab: 0
    property bool doNotDisturb: false
    property bool keepScreenOn: false
    property var notifServer: null
    signal toggleKeepScreenOn()

    readonly property var navItems: [
        { title: "Control Center", icon: "󰋜", accent: "#88c0d0" },
        { title: "System Monitor", icon: "󰍛", accent: "#81a1c1" },
        { title: "Notifications",  icon: "󰂚", accent: "#ebcb8b" },
        { title: "Tasks & Todo",   icon: "󰄬", accent: "#a3be8c" },
        { title: "Notes",          icon: "󰠮", accent: "#b48ead" }
    ]

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function focusActiveTab() {
        if (activeTab === 0) controlTab.forceActiveFocus()
        else if (activeTab === 1) monitorTab.forceActiveFocus()
        else if (activeTab === 2) notifTab.forceActiveFocus()
        else if (activeTab === 3) todoTab.forceActiveFocus()
        else if (activeTab === 4) notesTab.forceActiveFocus()
        else rootFocus.forceActiveFocus()
    }

    onActiveTabChanged: {
        if (isOpen) Qt.callLater(focusActiveTab)
    }

    function open(tabIdx) {
        if (typeof tabIdx === "number" && tabIdx >= 0) activeTab = tabIdx
        if (isOpen && !closeAnim.running) {
            focusActiveTab()
            return
        }
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        Qt.callLater(focusActiveTab)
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

    function toggleTab(tabIdx) {
        if (typeof tabIdx === "number" && tabIdx >= 0) {
            if (isOpen && !closeAnim.running && activeTab === tabIdx) {
                close()
            } else {
                open(tabIdx)
            }
        } else {
            toggle()
        }
    }

    function nextTab() {
        activeTab = (activeTab + 1) % navItems.length
    }

    function prevTab() {
        activeTab = (activeTab - 1 + navItems.length) % navItems.length
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: dashPanel; property: "anchors.topMargin"; from: -(dashPanel.height + 20); to: 10; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: dashPanel; property: "opacity"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
        onFinished: dashWindow.focusActiveTab()
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: dashPanel; property: "anchors.topMargin"; to: -(dashPanel.height + 20); duration: 160; easing.type: Easing.InCubic }
        NumberAnimation { target: dashPanel; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
        onFinished: dashWindow.isOpen = false
    }

    MouseArea {
        anchors.fill: parent
        onClicked: dashWindow.close()
    }

    FocusScope {
        id: rootFocus
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: event => {
            dashWindow.close()
            event.accepted = true
        }
        Keys.onTabPressed: event => {
            dashWindow.nextTab()
            event.accepted = true
        }
        Keys.onBacktabPressed: event => {
            dashWindow.prevTab()
            event.accepted = true
        }
        Keys.onPressed: event => {
            if (event.modifiers & Qt.AltModifier) {
                if (event.key === Qt.Key_1) { dashWindow.activeTab = 0; event.accepted = true }
                else if (event.key === Qt.Key_2) { dashWindow.activeTab = 1; event.accepted = true }
                else if (event.key === Qt.Key_3) { dashWindow.activeTab = 2; event.accepted = true }
                else if (event.key === Qt.Key_4) { dashWindow.activeTab = 3; event.accepted = true }
                else if (event.key === Qt.Key_5) { dashWindow.activeTab = 4; event.accepted = true }
            } else if (event.key === Qt.Key_W && !(event.modifiers & Qt.ControlModifier)) {
                dashWindow.close()
                Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "toggle"])
                event.accepted = true
            }
        }

        Rectangle {
            id: dashPanel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 10
            width: 920
            height: 660
            radius: 20
            color: "#f22e3440"
            border.width: 1
            border.color: "#434c5e"
            opacity: 0.0

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10

                // =================================================
                // TOP TAB BAR
                // =================================================
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    Layout.minimumHeight: 40
                    Layout.maximumHeight: 40
                    spacing: 8

                    Item {
                        Layout.fillHeight: true
                        Layout.preferredWidth: tabsRow.implicitWidth
                        Layout.preferredHeight: 40

                        Row {
                            id: tabsRow
                            property int childRevision: 0
                            onChildrenChanged: childRevision++
                            anchors.left: parent.left
                            anchors.top: parent.top
                            height: parent.height
                            spacing: 6

                            Repeater {
                                model: dashWindow.navItems

                                Rectangle {
                                    id: tabPill
                                    readonly property bool isCurrent: index === dashWindow.activeTab
                                    width: tabContent.implicitWidth + 24
                                    height: 34
                                    anchors.verticalCenter: parent.verticalCenter
                                    radius: 10
                                    color: isCurrent
                                           ? "#3b4252"
                                           : (tabMouse.containsMouse ? "#3b4252" : "transparent")
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Row {
                                        id: tabContent
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.icon
                                            color: modelData.accent
                                            font.family: dashWindow.appFont
                                            font.pixelSize: 15
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.title
                                            color: tabPill.isCurrent ? modelData.accent : "#7b88a1"
                                            font.family: dashWindow.appFont
                                            font.pixelSize: 12
                                            font.bold: tabPill.isCurrent
                                        }
                                    }

                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 2
                                        width: 7
                                        height: 7
                                        radius: 3.5
                                        color: tabPill.isCurrent ? "#242933" : "#ebcb8b"
                                        visible: index === 2 && dashWindow.notifServer && dashWindow.notifServer.trackedNotifications.values.length > 0
                                    }

                                    MouseArea {
                                        id: tabMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            dashWindow.activeTab = index
                                            dashWindow.focusActiveTab()
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: tabIndicator
                            readonly property Item currentItem: {
                                let rev = tabsRow.childRevision
                                return tabsRow.children[dashWindow.activeTab] || null
                            }
                            x: currentItem ? currentItem.x : 0
                            y: parent.height - 3
                            width: currentItem ? currentItem.width : 0
                            z: 2
                            height: 3
                            radius: 1.5
                            color: dashWindow.navItems[dashWindow.activeTab].accent
                            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 160 } }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Wallpaper
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: wallTabM.containsMouse ? "#434c5e" : "#3b4252"
                        border.width: 1
                        border.color: "#4c566a"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰸉"
                            color: wallTabM.containsMouse ? "#88c0d0" : "#8f9bb3"
                            font.family: dashWindow.appFont
                            font.pixelSize: 15
                        }
                        MouseArea {
                            id: wallTabM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dashWindow.close()
                                Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "toggle"])
                            }
                        }
                    }

                    // Power
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: pwrTabM.containsMouse ? "#434c5e" : "#3b4252"
                        border.width: 1
                        border.color: pwrTabM.containsMouse ? "#bf616a" : "#4c566a"
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on border.color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰐥"
                            color: pwrTabM.containsMouse ? "#bf616a" : "#8f9bb3"
                            font.family: dashWindow.appFont
                            font.pixelSize: 15
                        }
                        MouseArea {
                            id: pwrTabM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dashWindow.activeTab = 0
                                controlTab.focusPowerOff()
                            }
                        }
                    }

                    // Contextual Add
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        visible: dashWindow.activeTab === 3 || dashWindow.activeTab === 4
                        color: addHeaderM.containsMouse ? "#434c5e" : "#3b4252"
                        border.width: 1
                        border.color: "#4c566a"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "+"
                            color: "#eceff4"
                            font.family: dashWindow.appFont
                            font.pixelSize: 16
                            font.bold: true
                        }
                        MouseArea {
                            id: addHeaderM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (dashWindow.activeTab === 3) todoTab.focusInput()
                                else if (dashWindow.activeTab === 4) notesTab.startNewNote()
                            }
                        }
                    }

                    // Close
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 9
                        color: closeHeaderM.containsMouse ? "#bf616a" : "#3b4252"
                        border.width: 1
                        border.color: closeHeaderM.containsMouse ? "#bf616a" : "#4c566a"
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on border.color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeHeaderM.containsMouse ? "#242933" : "#d8dee9"
                            font.family: dashWindow.appFont
                            font.pixelSize: 13
                            font.bold: true
                        }
                        MouseArea {
                            id: closeHeaderM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dashWindow.close()
                        }
                    }
                }

                // =================================================
                // HINT ROW
                // =================================================
                Rectangle {
                    Layout.alignment: Qt.AlignLeft
                    Layout.preferredWidth: hintTxt.implicitWidth + 16
                    Layout.preferredHeight: 22
                    radius: 6
                    color: "#242933"
                    border.width: 1
                    border.color: "#3b4252"

                    Text {
                        id: hintTxt
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: {
                            if (dashWindow.activeTab === 0) return "Tab: tabs • hjkl/Arrows: move • Enter: toggle"
                            if (dashWindow.activeTab === 1) return "Tab: tabs • hjkl/Arrows: inspect • r: refresh"
                            if (dashWindow.activeTab === 2) return "Tab: tabs • jk: select • x: dismiss • c: clear • d: DND"
                            if (dashWindow.activeTab === 3) return "Tab: tabs • i: add • jk: select • Space: done • x: del"
                            return "Tab: tabs • /: search • jk: select • Enter: edit • n: new"
                        }
                        color: "#7b88a1"
                        font.family: dashWindow.appFont
                        font.pixelSize: 10
                    }
                }

                // =================================================
                // CONTENT
                // =================================================
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ControlTab {
                        id: controlTab
                        anchors.fill: parent
                        visible: dashWindow.activeTab === 0
                        isActive: dashWindow.visible && dashWindow.activeTab === 0
                        appFont: dashWindow.appFont
                        doNotDisturb: dashWindow.doNotDisturb
                        keepScreenOn: dashWindow.keepScreenOn
                        onToggleDnd: dashWindow.doNotDisturb = !dashWindow.doNotDisturb
                        onToggleKeepScreenOn: dashWindow.toggleKeepScreenOn()
                        onRequestClose: dashWindow.close()
                    }

                    MonitorTab {
                        id: monitorTab
                        anchors.fill: parent
                        visible: dashWindow.activeTab === 1
                        isActive: dashWindow.visible && dashWindow.activeTab === 1
                        appFont: dashWindow.appFont
                    }

                    NotifTab {
                        id: notifTab
                        anchors.fill: parent
                        visible: dashWindow.activeTab === 2
                        appFont: dashWindow.appFont
                        notifModel: dashWindow.notifServer ? dashWindow.notifServer.trackedNotifications : null
                        doNotDisturb: dashWindow.doNotDisturb
                        onToggleDnd: dashWindow.doNotDisturb = !dashWindow.doNotDisturb
                    }

                    TodoTab {
                        id: todoTab
                        anchors.fill: parent
                        visible: dashWindow.activeTab === 3
                        appFont: dashWindow.appFont
                        onReturnFocus: todoTab.forceActiveFocus()
                    }

                    NotesTab {
                        id: notesTab
                        anchors.fill: parent
                        visible: dashWindow.activeTab === 4
                        appFont: dashWindow.appFont
                        onReturnFocus: notesTab.forceActiveFocus()
                        onRequestClose: dashWindow.close()
                    }
                }
            }
        }
    }
}
