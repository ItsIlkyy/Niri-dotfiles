import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

Item {
    id: notifRoot

    property string appFont: "FiraCode Nerd Font"
    property var notifModel: null
    property bool doNotDisturb: false
    signal toggleDnd()

    property int selectedIndex: 0

    readonly property var notifList: {
        if (!notifModel || !notifModel.values) return []
        return notifModel.values
    }

    function dismissAt(idx) {
        if (idx < 0 || idx >= notifList.length) return
        let item = notifList[idx]
        if (item && typeof item.dismiss === "function") {
            item.dismiss()
        } else if (item && item.notification && typeof item.notification.dismiss === "function") {
            item.notification.dismiss()
        }
    }

    function clearAll() {
        let items = notifList.slice()
        for (let i = 0; i < items.length; i++) {
            let item = items[i]
            if (item && typeof item.dismiss === "function") {
                item.dismiss()
            } else if (item && item.notification && typeof item.notification.dismiss === "function") {
                item.notification.dismiss()
            }
        }
        selectedIndex = 0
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

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: notifList.length + (notifList.length === 1 ? " notification" : " notifications")
                color: "#8f9bb3"
                font.family: notifRoot.appFont
                font.pixelSize: 12
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                height: 30
                width: dndRow.implicitWidth + 16
                radius: 8
                color: notifRoot.doNotDisturb ? "#ebcb8b" : "#353c4a"
                border.width: 1
                border.color: notifRoot.doNotDisturb ? "#ebcb8b" : "#4c566a"

                Row {
                    id: dndRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: notifRoot.doNotDisturb ? "󰂛" : "󰂚"
                        color: notifRoot.doNotDisturb ? "#242933" : "#eceff4"
                        font.family: notifRoot.appFont
                        font.pixelSize: 12
                    }
                    Text {
                        text: notifRoot.doNotDisturb ? "DND On (d)" : "DND Off (d)"
                        color: notifRoot.doNotDisturb ? "#242933" : "#eceff4"
                        font.family: notifRoot.appFont
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: notifRoot.toggleDnd()
                }
            }

            Rectangle {
                height: 30
                width: clearTxt.implicitWidth + 16
                radius: 8
                color: clearM.containsMouse ? "#bf616a" : "#353c4a"
                border.width: 1
                border.color: "#bf616a"

                Text {
                    id: clearTxt
                    anchors.centerIn: parent
                    text: "Clear All (c)"
                    color: clearM.containsMouse ? "#242933" : "#eceff4"
                    font.family: notifRoot.appFont
                    font.pixelSize: 11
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

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                visible: notifList.length === 0
                text: "No notifications"
                color: "#7b88a1"
                font.family: notifRoot.appFont
                font.pixelSize: 13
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
                    height: cardCol.implicitHeight + 22
                    radius: 12
                    readonly property bool isSel: index === notifRoot.selectedIndex
                    readonly property var nItem: modelData
                    color: isSel ? "#3b4252" : "#353c4a"
                    border.width: isSel ? 1.5 : 1
                    border.color: isSel ? "#ebcb8b" : "#434c5e"

                    ColumnLayout {
                        id: cardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 11
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.fillWidth: true
                                text: (nItem && nItem.appName) ? nItem.appName : "notify-send"
                                color: "#ebcb8b"
                                font.family: notifRoot.appFont
                                font.pixelSize: 11
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                width: 22
                                height: 22
                                radius: 6
                                color: dismissM.containsMouse ? "#bf616a" : "#2e3440"

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: dismissM.containsMouse ? "#242933" : "#d8dee9"
                                    font.family: notifRoot.appFont
                                    font.pixelSize: 10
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
                            wrapMode: Text.Wrap
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.rightMargin: 32
                        cursorShape: Qt.PointingHandCursor
                        onClicked: notifRoot.selectedIndex = index
                    }
                }
            }
        }
    }
}
