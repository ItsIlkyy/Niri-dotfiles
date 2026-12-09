import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

Scope {
    id: popupRoot

    property string appFont: "FiraCode Nerd Font"
    property bool doNotDisturb: false
    property var server: null
    property int maxVisible: 4
    property int defaultTimeoutMs: 5000

    ListModel {
        id: popupModel
    }

    function dismissPopupById(notifId) {
        for (let i = popupModel.count - 1; i >= 0; i--) {
            if (popupModel.get(i).notifId === notifId) {
                popupModel.remove(i)
            }
        }
    }

    function addPopup(notif) {
        if (!notif || popupRoot.doNotDisturb) return

        dismissPopupById(notif.id)

        let timeout = (notif.expireTimeout && notif.expireTimeout > 0)
            ? notif.expireTimeout * 1000
            : popupRoot.defaultTimeoutMs

        popupModel.insert(0, {
            notifId: notif.id,
            appName: notif.appName || "notify-send",
            summary: notif.summary || "Notification",
            body: notif.body || "",
            urgency: notif.urgency !== undefined ? notif.urgency : 1,
            timeoutMs: timeout,
            notifRef: notif
        })

        while (popupModel.count > popupRoot.maxVisible) {
            popupModel.remove(popupModel.count - 1)
        }
    }

    function urgencyBorder(urg) {
        if (urg === 2) return "#bf616a"
        if (urg === 0) return "#4c566a"
        return "#ebcb8b"
    }

    Connections {
        target: popupRoot.server
        ignoreUnknownSignals: true

        function onNotification(notif) {
            if (!notif) return
            notif.tracked = true
            popupRoot.addPopup(notif)
        }
    }

    PanelWindow {
        id: popupWindow

        visible: popupModel.count > 0 && !popupRoot.doNotDisturb
        color: "transparent"

        anchors {
            top: true
            right: true
        }
        margins {
            top: 44
            right: 14
        }

        implicitWidth: 360
        implicitHeight: Math.max(1, popupColumn.implicitHeight)

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        mask: Region {
            item: popupColumn
        }

        Column {
            id: popupColumn
            width: popupWindow.implicitWidth
            spacing: 10

            Repeater {
                model: popupModel

                Rectangle {
                    id: card
                    width: popupColumn.width
                    height: cardLayout.implicitHeight + 24
                    radius: 13
                    color: "#f52e3440"
                    border.width: 1.5
                    border.color: popupRoot.urgencyBorder(model.urgency)

                    property bool hovered: cardMouse.containsMouse || closeBtnMouse.containsMouse

                    x: 24
                    opacity: 0.0
                    Component.onCompleted: {
                        enterCardAnim.restart()
                    }

                    ParallelAnimation {
                        id: enterCardAnim
                        NumberAnimation { target: card; property: "x"; from: 24; to: 0; duration: 180; easing.type: Easing.OutCubic }
                        NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
                    }

                    Timer {
                        id: autoExpireTimer
                        interval: model.timeoutMs > 0 ? model.timeoutMs : 5000
                        running: popupWindow.visible && !card.hovered
                        repeat: false
                        onTriggered: popupRoot.dismissPopupById(model.notifId)
                    }

                    ColumnLayout {
                        id: cardLayout
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: model.appName
                                color: "#88c0d0"
                                font.family: popupRoot.appFont
                                font.pixelSize: 10
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                width: 20
                                height: 20
                                radius: 6
                                color: closeBtnMouse.containsMouse ? "#bf616a" : "#3b4252"

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: closeBtnMouse.containsMouse ? "#242933" : "#d8dee9"
                                    font.family: popupRoot.appFont
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                MouseArea {
                                    id: closeBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: popupRoot.dismissPopupById(model.notifId)
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: model.summary
                            color: "#eceff4"
                            font.family: popupRoot.appFont
                            font.pixelSize: 13
                            font.bold: true
                            wrapMode: Text.Wrap
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: model.body.length > 0
                            text: model.body
                            color: "#d8dee9"
                            font.family: popupRoot.appFont
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        anchors.rightMargin: 28
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (model.notifRef && model.notifRef.actions && model.notifRef.actions.length > 0) {
                                model.notifRef.actions[0].invoke()
                            }
                            popupRoot.dismissPopupById(model.notifId)
                        }
                    }
                }
            }
        }
    }
}
