import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

Scope {
    id: popupRoot

    property string appFont: "FiraCode Nerd Font"

    // Color palette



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
            appName: notif.appName || "Notification",
            summary: notif.summary || "Alert",
            body: notif.body || "",
            urgency: notif.urgency !== undefined ? notif.urgency : 1,
            timeoutMs: timeout,
            notifRef: notif
        })

        while (popupModel.count > popupRoot.maxVisible) {
            popupModel.remove(popupModel.count - 1)
        }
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
            top: 30
            right: 5
        }

        implicitWidth: 368
        implicitHeight: Math.max(1, popupColumn.implicitHeight) + 28

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        mask: Region {
            item: popupColumn
        }

        Column {
            id: popupColumn
            y: 14
            width: popupWindow.implicitWidth - 2
            spacing: 10

            Repeater {
                model: popupModel

                Rectangle {
                    id: shadow
                    x: 4
                    y: 4
                    width: popupColumn.width + 8
                    height: cardLayout.implicitHeight + 30 + 8
                    radius: 16
                    color: "#00000066"
                }

                Rectangle {
                    id: card
                    width: popupColumn.width
                    height: cardLayout.implicitHeight + 30
                    radius: 13
                    color: hovered ? "#fa3b4252" : "#f22e3440"

                    Behavior on color { ColorAnimation { duration: 140 } }

                    FrameJoin { visible: index === 0; side: "right"; corner: "top-right"; radius: 13; fillet: 12; color: card.color }
                    FrameJoin { visible: index === popupModel.count - 1; side: "right"; corner: "bottom-right"; radius: 13; fillet: 12; color: card.color }

                    property bool hovered: cardMouse.containsMouse || closeBtnMouse.containsMouse
                    readonly property color accentColor: popupRoot.urgencyAccent(model.urgency)
                    readonly property int totalTimeout: model.timeoutMs > 0 ? model.timeoutMs : 5000

                    function syncCountdown() {
                        if (!popupWindow.visible || card.hovered) {
                            expireTimer.stop()
                            progressAnim.pause()
                        } else {
                            if (progressAnim.paused) {
                                progressAnim.resume()
                            } else if (!progressAnim.running) {
                                timeoutFill.progress = 1.0
                                progressAnim.start()
                            }
                            if (!expireTimer.running) {
                                expireTimer.restart()
                            }
                        }
                    }

                    x: 24
                    opacity: 0.0
                    Component.onCompleted: {
                        enterCardAnim.restart()
                        Qt.callLater(syncCountdown)
                    }

                    onHoveredChanged: syncCountdown()

                    Connections {
                        target: popupWindow
                        function onVisibleChanged() {
                            card.syncCountdown()
                        }
                    }

                    ParallelAnimation {
                        id: enterCardAnim
                        NumberAnimation { target: card; property: "x"; from: 24; to: 0; duration: 180; easing.type: Easing.OutCubic }
                        NumberAnimation { target: card; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
                    }

                    Timer {
                        id: expireTimer
                        interval: card.totalTimeout
                        repeat: false
                        onTriggered: popupRoot.dismissPopupById(model.notifId)
                    }

                    NumberAnimation {
                        id: progressAnim
                        target: timeoutFill
                        property: "progress"
                        from: 1.0
                        to: 0.0
                        duration: card.totalTimeout
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (model.notifRef && model.notifRef.actions && model.notifRef.actions.length > 0) {
                                model.notifRef.actions[0].invoke()
                            }
                            popupRoot.dismissPopupById(model.notifId)
                        }
                    }

                    ColumnLayout {
                        id: cardLayout
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.topMargin: 12
                        anchors.bottomMargin: 18
                        spacing: 6

                        // Header: Urgency Pill + App Name + Close Button
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                height: 20
                                width: badgeRow.implicitWidth + 12
                                radius: 6
                                color: popupRoot.urgencyBadgeBg(model.urgency)
                                border.width: 1
                                border.color: card.accentColor

                                Row {
                                    id: badgeRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: popupRoot.urgencyIcon(model.urgency)
                                        color: card.accentColor
                                        font.family: popupRoot.appFont
                                        font.pixelSize: 11
                                    }

                                    Text {
                                        text: popupRoot.urgencyLabel(model.urgency)
                                        color: card.accentColor
                                        font.family: popupRoot.appFont
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: model.appName
                                color: "#a3d8e6"
                                font.family: popupRoot.appFont
                                font.pixelSize: 11
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                width: 22
                                height: 22
                                radius: 7
                                color: closeBtnMouse.containsMouse ? "#bf616a" : "#434d61"
                                border.width: 1
                                border.color: closeBtnMouse.containsMouse ? "#bf616a" : "#5a6882"
                                Behavior on color { ColorAnimation { duration: 110 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: closeBtnMouse.containsMouse ? "#242933" : "#eceff4"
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

                        // Summary Title
                        Text {
                            Layout.fillWidth: true
                            text: model.summary
                            color: "#eceff4"
                            font.family: popupRoot.appFont
                            font.pixelSize: 13
                            font.bold: true
                            wrapMode: Text.Wrap
                        }

                        // Body Copy
                        Text {
                            Layout.fillWidth: true
                            visible: model.body.length > 0
                            text: model.body
                            color: "#d8dee9"
                            font.family: popupRoot.appFont
                            font.pixelSize: 11
                            lineHeight: 1.2
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                        }

                        // Optional Action Pills
                        Flow {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6
                            visible: model.notifRef && model.notifRef.actions && model.notifRef.actions.length > 0

                            Repeater {
                                model: (model.notifRef && model.notifRef.actions) ? model.notifRef.actions : []

                                Rectangle {
                                    height: 24
                                    width: actTxt.implicitWidth + 16
                                    radius: 7
                                    color: actMouse.containsMouse ? card.accentColor : "#434d61"
                                    border.width: 1
                                    border.color: card.accentColor
                                    Behavior on color { ColorAnimation { duration: 110 } }

                                    Text {
                                        id: actTxt
                                        anchors.centerIn: parent
                                        text: modelData.text || "Open"
                                        color: actMouse.containsMouse ? "#242933" : "#eceff4"
                                        font.family: popupRoot.appFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: actMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            modelData.invoke()
                                            popupRoot.dismissPopupById(card.parent ? model.notifId : -1)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Inset Rounded Progress Bar
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.bottomMargin: 8
                        height: 4
                        radius: 2
                        color: "#2a303c"

                        Rectangle {
                            id: timeoutFill
                            property real progress: 1.0
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(progress > 0 ? 4 : 0, parent.width * progress)
                            radius: 2
                            color: card.accentColor
                        }
                    }
                }
            }
        }
    }
}
