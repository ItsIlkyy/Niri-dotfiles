import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray

PanelWindow {
    id: trayWindow

    property string appFont: "FiraCode Nerd Font"
    property bool isOpen: false

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins {
        bottom: 200
        left: 10 
    }
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function open() {
        if (isOpen) return
        closeAnim.stop()
        isOpen = true
        openAnim.restart()
        drawerCard.forceActiveFocus()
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

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: drawerCard; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
        NumberAnimation { target: drawerCard; property: "scale"; from: 0.92; to: 1.0; duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
        NumberAnimation { target: drawerCard; property: "x"; from: -14; to: 0; duration: 180; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: drawerCard; property: "opacity"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: drawerCard; property: "scale"; to: 0.92; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: drawerCard; property: "x"; to: -14; duration: 140; easing.type: Easing.InCubic }
        onFinished: trayWindow.isOpen = false
    }

    MouseArea {
        anchors.fill: parent
        onClicked: trayWindow.close()
    }

    Rectangle {
        id: drawerCard
        anchors.bottom: parent.bottom
        x: 0
        height: 44
        width: Math.max(44, trayRow.implicitWidth + 16)
        opacity: 0.0
        scale: 0.92
        transformOrigin: Item.Left
        radius: 10
        color: "#f22e3440"
        border.width: 1
        border.color: "#4c566a"
        focus: true

        MouseArea {
            anchors.fill: parent
        }

        Keys.onEscapePressed: trayWindow.close()

        Row {
            id: trayRow
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: SystemTray.items

                Rectangle {
                    width: 32
                    height: 32
                    radius: 8
                    color: itemMouse.containsMouse ? "#434c5e" : "#3b4252"
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: modelData.icon
                        sourceSize.width: 18
                        sourceSize.height: 18
                    }

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) {
                                modelData.activate()
                                trayWindow.close()
                            } else {
                                modelData.secondaryActivate()
                            }
                        }
                    }
                }
            }
        }
    }
}
