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
    margins {
        left: 10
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
        NumberAnimation { target: shellRow; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
        NumberAnimation { target: shellRow; property: "scale"; from: 0.95; to: 1.0; duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.04 }
        NumberAnimation { target: shellRow; property: "x"; from: -16; to: 0; duration: 190; easing.type: Easing.OutCubic }
        onFinished: dashWindow.focusActiveTab()
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: shellRow; property: "opacity"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: shellRow; property: "scale"; to: 0.95; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: shellRow; property: "x"; to: -16; duration: 140; easing.type: Easing.InCubic }
        onFinished: dashWindow.isOpen = false
    }

    MouseArea {
        anchors.fill: parent
        onClicked: dashWindow.close()
    }

    Row {
        id: shellRow
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        height: 620
        spacing: 10
        opacity: 0.0
        scale: 0.95
        transformOrigin: Item.Left

        FocusScope {
            id: rootFocus
            width: leftRail.width + mainCard.width + 10
            height: 620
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

            Row {
                anchors.fill: parent
                spacing: 10

                // =================================================
                // LEFT VERTICAL NAVIGATION RAIL
                // =================================================
                Rectangle {
                    id: leftRail
                    width: 54
                    height: parent.height
                    radius: 16
                    color: "#f2242933"
                    border.width: 1
                    border.color: "#3b4252"

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 8

                        Repeater {
                            model: dashWindow.navItems

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                width: 38
                                height: 38
                                radius: 11
                                readonly property bool isCurrent: index === dashWindow.activeTab
                                color: isCurrent
                                       ? modelData.accent
                                       : (railMouse.containsMouse ? "#3b4252" : "transparent")
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    color: isCurrent ? "#242933" : "#d8dee9"
                                    font.family: dashWindow.appFont
                                    font.pixelSize: 17
                                }

                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: isCurrent ? "#242933" : "#ebcb8b"
                                    visible: index === 2 && dashWindow.notifServer && dashWindow.notifServer.trackedNotifications.values.length > 0
                                }

                                MouseArea {
                                    id: railMouse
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

                        Item { Layout.fillHeight: true }

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 38
                            height: 38
                            radius: 11
                            color: wallRailM.containsMouse ? "#3b4252" : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                text: "󰸉"
                                color: "#8f9bb3"
                                font.family: dashWindow.appFont
                                font.pixelSize: 16
                            }
                            MouseArea {
                                id: wallRailM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dashWindow.close()
                                    Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "toggle"])
                                }
                            }
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 38
                            height: 38
                            radius: 11
                            color: pwrRailM.containsMouse ? "#3b4252" : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                text: "󰐥"
                                color: pwrRailM.containsMouse ? "#bf616a" : "#8f9bb3"
                                font.family: dashWindow.appFont
                                font.pixelSize: 16
                            }
                            MouseArea {
                                id: pwrRailM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dashWindow.activeTab = 0
                                    controlTab.focusPowerOff()
                                }
                            }
                        }
                    }
                }

                // =================================================
                // RIGHT MAIN CONTENT CARD
                // =================================================
                Rectangle {
                    id: mainCard
                    width: 780
                    height: parent.height
                    radius: 18
                    color: "#f52e3440"
                    border.width: 1
                    border.color: "#434c5e"

                    MouseArea {
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            Layout.maximumHeight: 34
                            spacing: 10

                            Text {
                                Layout.minimumWidth: implicitWidth
                                text: dashWindow.navItems[dashWindow.activeTab].title
                                color: "#eceff4"
                                font.family: dashWindow.appFont
                                font.pixelSize: 19
                                font.bold: true
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.maximumWidth: hintTxt.implicitWidth + 16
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

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                width: 32
                                height: 32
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

                            Rectangle {
                                width: 32
                                height: 32
                                radius: 9
                                color: closeHeaderM.containsMouse ? "#bf616a" : "#3b4252"
                                border.width: 1
                                border.color: closeHeaderM.containsMouse ? "#bf616a" : "#4c566a"
                                Behavior on color { ColorAnimation { duration: 100 } }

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
    }
}
