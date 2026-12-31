import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

Item {
    id: notifRoot

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property var notifModel: null
    property bool doNotDisturb: false
    signal toggleDnd()

    property int selectedIndex: 0

    readonly property var notifList: {
        if (!notifModel || !notifModel.values) return []
        return notifModel.values
    }

    function unwrapNotif(item) {
        if (!item) return null
        return item.notification ? item.notification : item
    }

    function invokePrimaryAction(idx) {
        if (idx < 0 || idx >= notifList.length) return false
        let raw = notifList[idx]
        let n = unwrapNotif(raw)
        let actions = (n && n.actions) ? n.actions : ((raw && raw.actions) ? raw.actions : null)
        if (actions && actions.length > 0 && typeof actions[0].invoke === "function") {
            actions[0].invoke()
            dismissAt(idx)
            return true
        }
        return false
    }

    function dismissAt(idx) {
        if (idx < 0 || idx >= notifList.length) return
        let item = notifList[idx]
        let n = unwrapNotif(item)
        if (n && typeof n.dismiss === "function") {
            n.dismiss()
        } else if (item && typeof item.dismiss === "function") {
            item.dismiss()
        }
    }

    function clearAll() {
        let items = notifList.slice()
        for (let i = 0; i < items.length; i++) {
            let item = items[i]
            let n = unwrapNotif(item)
            if (n && typeof n.dismiss === "function") {
                n.dismiss()
            } else if (item && typeof item.dismiss === "function") {
                item.dismiss()
            }
        }
        selectedIndex = 0
    }

    function urgencyAccent(urg) {
        if (urg === 2) return "#bf616a"
        if (urg === 0) return "#88c0d0"
        return "#ebcb8b"
    }

    function urgencyBadgeBg(urg) {
        if (urg === 2) return "#4d353c"
        if (urg === 0) return "#364759"
        return "#4a4538"
    }

    function urgencyIcon(urg) {
        if (urg === 2) return "󰀨"
        if (urg === 0) return "󰋼"
        return "󰂚"
    }

    function urgencyLabel(urg) {
        if (urg === 2) return "CRITICAL"
        if (urg === 0) return "INFO"
        return "NOTICE"
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
            if (notifList.length > 0) {
                selectedIndex = Math.min(notifList.length - 1, selectedIndex + 1)
            }
            event.accepted = true
        } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
            if (notifList.length > 0) {
                selectedIndex = Math.max(0, selectedIndex - 1)
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (notifList.length > 0) {
                if (!invokePrimaryAction(selectedIndex)) {
                    dismissAt(selectedIndex)
                }
            }
            event.accepted = true
        } else if (event.key === Qt.Key_X) {
            dismissAt(selectedIndex)
            event.accepted = true
        } else if (event.key === Qt.Key_C) {
            clearAll()
            event.accepted = true
        } else if (event.key === Qt.Key_D) {
            notifRoot.toggleDnd()
            event.accepted = true
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // Top Header & Controls
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                height: 28
                width: countRow.implicitWidth + 16
                radius: 8
                color: "#353c4a"
                border.width: 1
                border.color: "#4c566a"

                Row {
                    id: countRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "󰂚"
                        color: notifList.length > 0 ? "#ebcb8b" : "#8f9bb3"
                        font.family: notifRoot.appFont
                        font.pixelSize: 12
                    }

                    Text {
                        text: notifList.length + (notifList.length === 1 ? " notification" : " notifications")
                        color: "#eceff4"
                        font.family: notifRoot.appFont
                        font.pixelSize: 11
                        font.bold: true
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                height: 30
                width: dndRow.implicitWidth + 16
                radius: 8
                color: notifRoot.doNotDisturb ? "#ebcb8b" : (dndM.containsMouse ? "#434d61" : "#353c4a")
                border.width: 1
                border.color: notifRoot.doNotDisturb ? "#ebcb8b" : "#5a6882"
                Behavior on color { ColorAnimation { duration: 110 } }

                Row {
                    id: dndRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: notifRoot.doNotDisturb ? "󰂛" : "󰂚"
                        color: notifRoot.doNotDisturb ? "#242933" : "#ebcb8b"
                        font.family: notifRoot.appFont
                        font.pixelSize: 12
                    }
                    Text {
                        text: notifRoot.doNotDisturb ? "DND On (d)" : "DND Off (d)"
                        color: notifRoot.doNotDisturb ? "#242933" : "#eceff4"
                        font.family: notifRoot.appFont
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                MouseArea {
                    id: dndM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: notifRoot.toggleDnd()
                }
            }

            Rectangle {
                height: 30
                width: clearRow.implicitWidth + 16
                radius: 8
                color: clearM.containsMouse ? "#bf616a" : "#353c4a"
                border.width: 1
                border.color: clearM.containsMouse ? "#bf616a" : "#7d4c55"
                Behavior on color { ColorAnimation { duration: 110 } }

                Row {
                    id: clearRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "󰆴"
                        color: clearM.containsMouse ? "#242933" : "#bf616a"
                        font.family: notifRoot.appFont
                        font.pixelSize: 12
                    }
                    Text {
                        text: "Clear All (c)"
                        color: clearM.containsMouse ? "#242933" : "#eceff4"
                        font.family: notifRoot.appFont
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                MouseArea {
                    id: clearM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: notifRoot.clearAll()
                }
            }
        }

        // Notification List or Empty State
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                anchors.centerIn: parent
                visible: notifList.length === 0
                width: 240
                height: 86
                radius: 12
                color: "#353c4a"
                border.width: 1
                border.color: "#4c566a"

                Column {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: notifRoot.doNotDisturb ? "󰂛" : "󰂜"
                        color: notifRoot.doNotDisturb ? "#ebcb8b" : "#88c0d0"
                        font.family: notifRoot.appFont
                        font.pixelSize: 22
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: notifRoot.doNotDisturb ? "Do Not Disturb is active" : "No notifications"
                        color: "#d8dee9"
                        font.family: notifRoot.appFont
                        font.pixelSize: 12
                    }
                }
            }

            ListView {
                id: notifView
                anchors.fill: parent
                visible: notifList.length > 0
                clip: true
                spacing: 10
                model: notifList

                delegate: Rectangle {
                    id: notifCard
                    width: notifView.width
                    height: cardCol.implicitHeight + 24
                    radius: 12
                    clip: true

                    readonly property bool isSel: index === notifRoot.selectedIndex
                    readonly property var nItem: notifRoot.unwrapNotif(modelData)
                    readonly property int urgVal: (nItem && nItem.urgency !== undefined) ? nItem.urgency : 1
                    readonly property color accentColor: notifRoot.urgencyAccent(urgVal)
                    readonly property var itemActions: (nItem && nItem.actions) ? nItem.actions : ((modelData && modelData.actions) ? modelData.actions : [])

                    color: isSel ? "#3e4759" : (cardMouse.containsMouse ? "#3a4252" : "#353c4a")
                    border.width: isSel ? 1.5 : 1
                    border.color: isSel ? accentColor : (cardMouse.containsMouse ? "#62718c" : "#4c566a")
                    Behavior on color { ColorAnimation { duration: 110 } }

                    // Clickable card surface (below close button & action pills)
                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        anchors.rightMargin: 36
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (notifRoot.selectedIndex === index) {
                                notifRoot.invokePrimaryAction(index)
                            } else {
                                notifRoot.selectedIndex = index
                            }
                        }
                    }

                    ColumnLayout {
                        id: cardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.topMargin: 12
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            // Urgency Badge
                            Rectangle {
                                height: 20
                                width: urgRow.implicitWidth + 12
                                radius: 6
                                color: notifRoot.urgencyBadgeBg(notifCard.urgVal)
                                border.width: 1
                                border.color: notifCard.accentColor

                                Row {
                                    id: urgRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: notifRoot.urgencyIcon(notifCard.urgVal)
                                        color: notifCard.accentColor
                                        font.family: notifRoot.appFont
                                        font.pixelSize: 10
                                    }
                                    Text {
                                        text: notifRoot.urgencyLabel(notifCard.urgVal)
                                        color: notifCard.accentColor
                                        font.family: notifRoot.appFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: (nItem && nItem.appName) ? nItem.appName : "Notification"
                                color: "#a3d8e6"
                                font.family: notifRoot.appFont
                                font.pixelSize: 11
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            // Dismiss Button
                            Rectangle {
                                width: 24
                                height: 24
                                radius: 7
                                color: dismissM.containsMouse ? "#bf616a" : "#434d61"
                                border.width: 1
                                border.color: dismissM.containsMouse ? "#bf616a" : "#5a6882"
                                Behavior on color { ColorAnimation { duration: 110 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: dismissM.containsMouse ? "#242933" : "#eceff4"
                                    font.family: notifRoot.appFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                MouseArea {
                                    id: dismissM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: notifRoot.dismissAt(index)
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (nItem && nItem.summary) ? nItem.summary : "Notification"
                            color: "#eceff4"
                            font.family: notifRoot.appFont
                            font.pixelSize: 13
                            font.bold: true
                            wrapMode: Text.Wrap
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: Boolean(nItem && nItem.body && nItem.body.length > 0)
                            text: (nItem && nItem.body) ? nItem.body : ""
                            color: "#d8dee9"
                            font.family: notifRoot.appFont
                            font.pixelSize: 11
                            lineHeight: 1.2
                            wrapMode: Text.Wrap
                        }

                        // Clickable Action Pills (when provided by the notification)
                        Flow {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6
                            visible: notifCard.itemActions && notifCard.itemActions.length > 0

                            Repeater {
                                model: notifCard.itemActions

                                Rectangle {
                                    height: 24
                                    width: actLabel.implicitWidth + 16
                                    radius: 7
                                    color: actM.containsMouse ? notifCard.accentColor : "#434d61"
                                    border.width: 1
                                    border.color: notifCard.accentColor
                                    Behavior on color { ColorAnimation { duration: 110 } }

                                    Text {
                                        id: actLabel
                                        anchors.centerIn: parent
                                        text: (modelData && modelData.text) ? modelData.text : "Action"
                                        color: actM.containsMouse ? "#242933" : "#eceff4"
                                        font.family: notifRoot.appFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: actM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            notifRoot.selectedIndex = index
                                            if (modelData && typeof modelData.invoke === "function") {
                                                modelData.invoke()
                                            }
                                            notifRoot.dismissAt(index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
