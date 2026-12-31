import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import Quickshell.Io
import ".."

PanelWindow {
    id: dashWindow

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool isOpen: false
    property int activeTab: 0
    property bool doNotDisturb: false
    property bool keepScreenOn: false
    property var notifServer: null
    signal toggleKeepScreenOn()

    readonly property var navItems: [
        { title: "Control Center", icon: "󰋜", accent: "#88c0d0", w: 1000, h: 660 },
        { title: "System Monitor", icon: "󰍛", accent: "#81a1c1", w: 920, h: 660 },
        { title: "Notifications",  icon: "󰂚", accent: "#ebcb8b", w: 720, h: 580 },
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
        else rootFocus.forceActiveFocus()
    }

    function revealContent() {
        contentReveal.restart()
        contentSlide.restart()
    }

    onActiveTabChanged: {
        if (isOpen) {
            revealContent()
            Qt.callLater(focusActiveTab)
        }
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
        revealContent()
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

    readonly property real frameThickness: 7

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: dashPanel; property: "anchors.topMargin"; from: -(dashPanel.height + 20); to: dashWindow.frameThickness; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { target: dashPanel; property: "opacity"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: dashPanel; property: "scale"; from: 0.94; to: 1.0; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.05 }
        onFinished: dashWindow.focusActiveTab()
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: dashPanel; property: "anchors.topMargin"; to: -(dashPanel.height + 20); duration: 180; easing.type: Easing.InCubic }
        NumberAnimation { target: dashPanel; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
        NumberAnimation { target: dashPanel; property: "scale"; to: 0.96; duration: 160; easing.type: Easing.InCubic }
        onFinished: dashWindow.isOpen = false
    }

    NumberAnimation {
        id: contentReveal
        target: contentArea
        property: "opacity"
        from: 0.15
        to: 1.0
        duration: 220
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: contentSlide
        target: contentInner
        property: "anchors.topMargin"
        from: 8
        to: 0
        duration: 260
        easing.type: Easing.OutCubic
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
            id: shadow
            x: (dashWindow.navItems[dashWindow.activeTab].w + 8) / 2 - 4
            y: dashWindow.frameThickness + 4
            width: dashWindow.navItems[dashWindow.activeTab].w + 8
            height: dashWindow.navItems[dashWindow.activeTab].h + 8
            radius: 25
            color: "#00000066"
        }

        Rectangle {
            id: dashPanel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: dashWindow.frameThickness
            width: dashWindow.navItems[dashWindow.activeTab].w
            height: dashWindow.navItems[dashWindow.activeTab].h
            radius: 22
            color: "transparent"
            border.width: 0
            clip: false
            opacity: 0.0
            transformOrigin: Item.Top

            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

            MouseArea {
                anchors.fill: parent
            }

            // Merged background joins to the screen frame
            MergedCardBg { side: "top"; radius: dashPanel.radius; fillet: 16; wallOverlap: 3; color: "#f22e3440" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8

                // =================================================
                // TOP TAB BAR (icon over label, fluid underline)
                // =================================================
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52
                    Layout.minimumHeight: 52
                    Layout.maximumHeight: 52
                    spacing: 8

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RowLayout {
                            id: tabsRow
                            property int childRevision: 0
                            onChildrenChanged: childRevision++
                            anchors.fill: parent
                            spacing: 4

                            Repeater {
                                model: dashWindow.navItems

                                Item {
                                    id: tabSlot
                                    readonly property bool isCurrent: index === dashWindow.activeTab
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.topMargin: 1
                                        anchors.bottomMargin: 7
                                        radius: 12
                                        color: (tabMouse.containsMouse && !tabSlot.isCurrent) ? "#333b49" : "transparent"
                                        Behavior on color { ColorAnimation { duration: 140 } }

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 2

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: modelData.icon
                                                color: tabSlot.isCurrent
                                                       ? modelData.accent
                                                       : (tabMouse.containsMouse ? "#c7d0de" : "#7b88a1")
                                                font.family: dashWindow.appFont
                                                font.pixelSize: 16
                                                Behavior on color { ColorAnimation { duration: 140 } }
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: modelData.title
                                                color: tabSlot.isCurrent ? modelData.accent : "#7b88a1"
                                                font.family: dashWindow.appFont
                                                font.pixelSize: 10
                                                font.bold: tabSlot.isCurrent
                                                Behavior on color { ColorAnimation { duration: 140 } }
                                            }
                                        }

                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.topMargin: 3
                                            anchors.rightMargin: 6
                                            width: 7
                                            height: 7
                                            radius: 3.5
                                            color: "#ebcb8b"
                                            visible: index === 2 && dashWindow.notifServer && dashWindow.notifServer.trackedNotifications.values.length > 0
                                        }

                                        MouseArea {
                                            id: tabMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (dashWindow.activeTab !== index) dashWindow.activeTab = index
                                                dashWindow.focusActiveTab()
                                            }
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
                            x: currentItem ? currentItem.x + currentItem.width * 0.28 : 0
                            width: currentItem ? currentItem.width * 0.44 : 0
                            y: parent.height - 5
                            height: 3
                            radius: 1.5
                            z: 2
                            color: dashWindow.navItems[dashWindow.activeTab].accent
                            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 180 } }
                        }
                    }

                    
                }

                // Divider under tabs
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: "#3b4252"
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
                            if (dashWindow.activeTab === 0) return "Tab: tabs • Arrows/hjkl: move • ↑↓: sliders • Enter: toggle"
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
                // CONTENT (morphs with the panel)
                // =================================================
                Item {
                    id: contentArea
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Item {
                        id: contentInner
                        anchors.fill: parent
                        anchors.topMargin: 0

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

                    }
                }
            }
        }
    }
}
