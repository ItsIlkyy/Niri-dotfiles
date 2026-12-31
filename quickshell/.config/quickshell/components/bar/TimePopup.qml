import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import Quickshell.Wayland

PanelWindow {
    id: timeWindow

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property bool isOpen: false
    property bool use24Hour: false
    property int activeTab: 0 // 0 = Clock, 1 = Calendar

    // Clock state
    property string dayName: ""
    property string hourText: ""
    property string minuteText: ""
    property string ampmText: ""
    property string dayNum: ""
    property string monthName: ""
    property string yearNum: ""
    property int currentSecond: 0
    property bool isNight: false

    // Calendar state
    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth()
    property var calendarDays: []

    readonly property var weekDayNames: [
        "SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"
    ]
    readonly property var shortWeekDays: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins {
        top: 0
        left: 0
    }
    color: "transparent"

    visible: isOpen || closeAnim.running

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function updateClock() {
        let now = new Date()
        let h24 = now.getHours()
        let m = now.getMinutes()
        let s = now.getSeconds()

        isNight = (h24 < 6 || h24 >= 18)
        dayName = weekDayNames[now.getDay()]

        if (use24Hour) {
            hourText = h24 < 10 ? "0" + h24 : "" + h24
            ampmText = ""
        } else {
            let h12 = h24 % 12
            if (h12 === 0) h12 = 12
            hourText = h12 < 10 ? "0" + h12 : "" + h12
            ampmText = h24 >= 12 ? "PM" : "AM"
        }

        minuteText = m < 10 ? "0" + m : "" + m
        currentSecond = s
        dayNum = "" + now.getDate()
        monthName = monthNames[now.getMonth()]
        yearNum = "" + now.getFullYear()
    }

    function buildCalendar() {
        let now = new Date()
        let todayY = now.getFullYear()
        let todayM = now.getMonth()
        let todayD = now.getDate()

        let firstDayOfWeek = new Date(viewYear, viewMonth, 1).getDay()
        let daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate()
        let daysInPrevMonth = new Date(viewYear, viewMonth, 0).getDate()

        let cells = []

        // Leading days from previous month
        for (let i = firstDayOfWeek - 1; i >= 0; i--) {
            cells.push({
                day: daysInPrevMonth - i,
                inMonth: false,
                isToday: false
            })
        }

        // Current month days
        for (let d = 1; d <= daysInMonth; d++) {
            cells.push({
                day: d,
                inMonth: true,
                isToday: (viewYear === todayY && viewMonth === todayM && d === todayD)
            })
        }

        // Trailing days to complete 6 rows (42 cells)
        let nextDay = 1
        while (cells.length < 42) {
            cells.push({
                day: nextDay++,
                inMonth: false,
                isToday: false
            })
        }

        calendarDays = cells
    }

    function prevMonth() {
        if (viewMonth === 0) {
            viewMonth = 11
            viewYear -= 1
        } else {
            viewMonth -= 1
        }
        buildCalendar()
    }

    function nextMonth() {
        if (viewMonth === 11) {
            viewMonth = 0
            viewYear += 1
        } else {
            viewMonth += 1
        }
        buildCalendar()
    }

    function resetToday() {
        let now = new Date()
        viewYear = now.getFullYear()
        viewMonth = now.getMonth()
        buildCalendar()
    }

    function cycleTab() {
        activeTab = (activeTab + 1) % 2
        if (activeTab === 1) buildCalendar()
        else updateClock()
    }

    function openWithTab(tabIdx) {
        if (isOpen && !closeAnim.running) {
            if (activeTab === tabIdx) {
                close()
            } else {
                activeTab = tabIdx
                if (tabIdx === 1) resetToday()
                else updateClock()
                cardFocus.forceActiveFocus()
            }
            return
        }

        closeAnim.stop()
        activeTab = tabIdx
        updateClock()
        resetToday()
        isOpen = true
        openAnim.restart()
        cardFocus.forceActiveFocus()
    }

    function close() {
        if (!isOpen && !openAnim.running) return
        openAnim.stop()
        closeAnim.restart()
    }

    onUse24HourChanged: updateClock()
    Component.onCompleted: {
        updateClock()
        buildCalendar()
    }

    Timer {
        interval: 250
        running: timeWindow.visible
        repeat: true
        onTriggered: timeWindow.updateClock()
    }

    // --- Pop-in Animation ---
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: cardFocus; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
        NumberAnimation { target: cardFocus; property: "scale"; from: 0.92; to: 1.0; duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
        NumberAnimation { target: cardFocus; property: "x"; from: -14; to: 0; duration: 180; easing.type: Easing.OutCubic }
        onFinished: cardFocus.forceActiveFocus()
    }

    // --- Pop-out Exit Animation ---
    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: cardFocus; property: "opacity"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: cardFocus; property: "scale"; to: 0.92; duration: 140; easing.type: Easing.InCubic }
        NumberAnimation { target: cardFocus; property: "x"; to: -14; duration: 140; easing.type: Easing.InCubic }
        onFinished: timeWindow.isOpen = false
    }

    // Click outside card to close
    MouseArea {
        anchors.fill: parent
        onClicked: timeWindow.close()
    }

    Rectangle {
        id: shadow
        x: 4
        y: 20
        width: 308
        height: (timeWindow.activeTab === 0 ? 276 : 336) + 8
        radius: 17
        color: "#00000066"
    }

    Rectangle {
        id: cardFocus
        x: 0
        y: 16
        width: 300
        height: timeWindow.activeTab === 0 ? 276 : 336
        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        opacity: 0.0
        scale: 0.92
        transformOrigin: Item.Left
        radius: 14
        color: "transparent"
        border.width: 0
        clip: false
        focus: true

        MergedCardBg { side: "left"; radius: 14; fillet: 14; wallOverlap: 3; color: "#f22e3440" }

        MouseArea {
            anchors.fill: parent
            onClicked: cardFocus.forceActiveFocus()
        }

        Keys.onEscapePressed: event => {
            timeWindow.close()
            event.accepted = true
        }
        Keys.onTabPressed: event => {
            timeWindow.cycleTab()
            event.accepted = true
        }
        Keys.onBacktabPressed: event => {
            timeWindow.cycleTab()
            event.accepted = true
        }
        Keys.onLeftPressed: event => {
            timeWindow.cycleTab()
            event.accepted = true
        }
        Keys.onRightPressed: event => {
            timeWindow.cycleTab()
            event.accepted = true
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // =================================================
            // TOP SEGMENTED TAB SWITCHER (Clock <-> Calendar)
            // =================================================
            Rectangle {
                Layout.fillWidth: true
                height: 34
                radius: 9
                color: "#242933"
                border.width: 1
                border.color: "#3b4252"

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 4

                    // Clock Tab Pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: timeWindow.activeTab === 0
                               ? "#3b4252"
                               : (clockTabMouse.containsMouse ? "#2e3440" : "transparent")
                        border.width: timeWindow.activeTab === 0 ? 1 : 0
                        border.color: "#ebcb8b"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰥔"
                                color: timeWindow.activeTab === 0 ? "#ebcb8b" : "#8f9bb3"
                                font.family: timeWindow.appFont
                                font.pixelSize: 13
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Clock"
                                color: timeWindow.activeTab === 0 ? "#eceff4" : "#8f9bb3"
                                font.family: timeWindow.appFont
                                font.pixelSize: 12
                                font.bold: timeWindow.activeTab === 0
                            }
                        }

                        MouseArea {
                            id: clockTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                timeWindow.activeTab = 0
                                timeWindow.updateClock()
                                cardFocus.forceActiveFocus()
                            }
                        }
                    }

                    // Calendar Tab Pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: timeWindow.activeTab === 1
                               ? "#3b4252"
                               : (calTabMouse.containsMouse ? "#2e3440" : "transparent")
                        border.width: timeWindow.activeTab === 1 ? 1 : 0
                        border.color: "#a3be8c"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰃭"
                                color: timeWindow.activeTab === 1 ? "#a3be8c" : "#8f9bb3"
                                font.family: timeWindow.appFont
                                font.pixelSize: 13
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Calendar"
                                color: timeWindow.activeTab === 1 ? "#eceff4" : "#8f9bb3"
                                font.family: timeWindow.appFont
                                font.pixelSize: 12
                                font.bold: timeWindow.activeTab === 1
                            }
                        }

                        MouseArea {
                            id: calTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                timeWindow.activeTab = 1
                                timeWindow.buildCalendar()
                                cardFocus.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // =================================================
            // VIEW 0: CLOCK VIEW
            // =================================================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: timeWindow.activeTab === 0
                spacing: 10

                // Day Header
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: timeWindow.isNight ? "󰖔" : "󰖙"
                        color: "#81a1c1"
                        font.family: timeWindow.appFont
                        font.pixelSize: 17
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: timeWindow.dayName
                        color: "#81a1c1"
                        font.family: timeWindow.appFont
                        font.pixelSize: 13
                        font.bold: true
                        font.letterSpacing: 1.2
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: "#3b4252"
                }

                // Large Digital Readout
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillHeight: true
                    spacing: 14

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: timeWindow.hourText
                        color: "#eceff4"
                        font.family: timeWindow.appFont
                        font.pixelSize: 54
                        font.bold: true
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Repeater {
                            model: 3
                            Rectangle {
                                width: 4
                                height: 4
                                radius: 2
                                color: "#81a1c1"
                                opacity: (timeWindow.currentSecond % 2 === 0) ? 1.0 : 0.45
                                Behavior on opacity { NumberAnimation { duration: 180 } }
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: timeWindow.minuteText
                        color: "#eceff4"
                        font.family: timeWindow.appFont
                        font.pixelSize: 54
                        font.bold: true
                    }

                    Text {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        visible: !timeWindow.use24Hour
                        text: timeWindow.ampmText
                        color: "#88c0d0"
                        font.family: timeWindow.appFont
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: "#3b4252"
                }

                // Date Pills
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: timeWindow.dayNum
                        color: "#eceff4"
                        font.family: timeWindow.appFont
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 4
                        radius: 2
                        color: "#4c566a"
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        width: monthPillText.implicitWidth + 18
                        radius: 12
                        color: "#3b4252"
                        border.width: 1
                        border.color: "#434c5e"

                        Text {
                            id: monthPillText
                            anchors.centerIn: parent
                            text: timeWindow.monthName
                            color: "#d8dee9"
                            font.family: timeWindow.appFont
                            font.pixelSize: 12
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 4
                        radius: 2
                        color: "#4c566a"
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        width: yearPillText.implicitWidth + 18
                        radius: 12
                        color: "#3b4252"
                        border.width: 1
                        border.color: "#434c5e"

                        Text {
                            id: yearPillText
                            anchors.centerIn: parent
                            text: timeWindow.yearNum
                            color: "#d8dee9"
                            font.family: timeWindow.appFont
                            font.pixelSize: 12
                        }
                    }
                }

                // SYS.CLK Seconds Slider
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "SYS.CLK"
                        color: "#7b88a1"
                        font.family: timeWindow.appFont
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                    }

                    Item {
                        id: secTrack
                        Layout.fillWidth: true
                        height: 16

                        readonly property real progress: timeWindow.currentSecond / 59.0

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 4
                            radius: 2
                            color: "#3b4252"
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(4, secTrack.width * secTrack.progress)
                            height: 4
                            radius: 2
                            color: "#81a1c1"
                            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(secTrack.width - width, (secTrack.width * secTrack.progress) - (width / 2)))
                            width: 14
                            height: 14
                            radius: 7
                            color: "#3388c0d0"
                            border.width: 1
                            border.color: "#81a1c1"
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: 3
                                color: "#88c0d0"
                            }
                        }
                    }

                    Text {
                        Layout.preferredWidth: 18
                        horizontalAlignment: Text.AlignRight
                        text: timeWindow.currentSecond < 10 ? "0" + timeWindow.currentSecond : "" + timeWindow.currentSecond
                        color: "#81a1c1"
                        font.family: timeWindow.appFont
                        font.pixelSize: 11
                        font.bold: true
                    }
                }
            }

            // =================================================
            // VIEW 1: CALENDAR VIEW
            // =================================================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: timeWindow.activeTab === 1
                spacing: 8

                // Month Navigation Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 7
                        color: prevBtnMouse.containsMouse ? "#434c5e" : "#3b4252"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰅁"
                            color: "#88c0d0"
                            font.family: timeWindow.appFont
                            font.pixelSize: 15
                        }

                        MouseArea {
                            id: prevBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                timeWindow.prevMonth()
                                cardFocus.forceActiveFocus()
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: timeWindow.monthNames[timeWindow.viewMonth] + " " + timeWindow.viewYear
                        color: "#eceff4"
                        font.family: timeWindow.appFont
                        font.pixelSize: 13
                        font.bold: true
                    }

                    Rectangle {
                        height: 28
                        width: todayText.implicitWidth + 14
                        radius: 7
                        color: todayBtnMouse.containsMouse ? "#434c5e" : "#3b4252"
                        border.width: 1
                        border.color: "#4c566a"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            id: todayText
                            anchors.centerIn: parent
                            text: "Today"
                            color: "#a3be8c"
                            font.family: timeWindow.appFont
                            font.pixelSize: 11
                            font.bold: true
                        }

                        MouseArea {
                            id: todayBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                timeWindow.resetToday()
                                cardFocus.forceActiveFocus()
                            }
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 7
                        color: nextBtnMouse.containsMouse ? "#434c5e" : "#3b4252"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰅂"
                            color: "#88c0d0"
                            font.family: timeWindow.appFont
                            font.pixelSize: 15
                        }

                        MouseArea {
                            id: nextBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                timeWindow.nextMonth()
                                cardFocus.forceActiveFocus()
                            }
                        }
                    }
                }

                // Weekday Column Labels
                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    columnSpacing: 4
                    rowSpacing: 4

                    Repeater {
                        model: timeWindow.shortWeekDays

                        Item {
                            Layout.fillWidth: true
                            height: 20

                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                color: (index === 0 || index === 6) ? "#81a1c1" : "#8f9bb3"
                                font.family: timeWindow.appFont
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }
                    }
                }

                // 6x7 Calendar Day Grid
                GridLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 7
                    columnSpacing: 4
                    rowSpacing: 4

                    Repeater {
                        model: timeWindow.calendarDays

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: modelData.isToday
                                   ? "#a3be8c"
                                   : (dayCellMouse.containsMouse && modelData.inMonth ? "#3b4252" : "transparent")
                            border.width: modelData.isToday ? 0 : (dayCellMouse.containsMouse && modelData.inMonth ? 1 : 0)
                            border.color: "#4c566a"
                            Behavior on color { ColorAnimation { duration: 90 } }

                            Text {
                                anchors.centerIn: parent
                                text: "" + modelData.day
                                color: modelData.isToday
                                       ? "#242933"
                                       : (modelData.inMonth ? "#eceff4" : "#4c566a")
                                font.family: timeWindow.appFont
                                font.pixelSize: 12
                                font.bold: modelData.isToday
                            }

                            MouseArea {
                                id: dayCellMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: cardFocus.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }
    }
}
