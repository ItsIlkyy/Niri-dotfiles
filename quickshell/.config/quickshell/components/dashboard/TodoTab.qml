import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

FocusScope {
    id: root

    property string appFont: "FiraCode Nerd Font"

    // Color palette


    signal returnFocus()

    readonly property string stateFile: Quickshell.env("HOME") + "/.config/quickshell/state/todos.json"
    property var todos: []
    property int filterMode: 0 // 0: All, 1: Active, 2: Done
    property int selectedIndex: 0

    // Vim & editing state
    property string pendingKey: ""
    property var yankedTodo: null
    property var undoStack: []
    property int editingOrigIndex: -1

    readonly property int totalCount: todos.length
    readonly property int doneCount: todos.filter(t => t.done).length
    readonly property real completionRatio: totalCount > 0 ? (doneCount / totalCount) : 0

    readonly property var filteredTodos: {
        let out = []
        for (let i = 0; i < todos.length; i++) {
            let t = todos[i]
            if (filterMode === 1 && t.done) continue
            if (filterMode === 2 && !t.done) continue
            out.push({ item: t, origIndex: i })
        }
        return out
    }

    onFilteredTodosChanged: {
        if (filteredTodos.length === 0) selectedIndex = 0
        else if (selectedIndex >= filteredTodos.length) selectedIndex = filteredTodos.length - 1
    }

    Component.onCompleted: {
        if (visible) Qt.callLater(() => root.forceActiveFocus())
    }

    onVisibleChanged: {
        if (visible) {
            pendingKey = ""
            editingOrigIndex = -1
            Qt.callLater(() => {
                if (!taskInput.activeFocus) {
                    root.forceActiveFocus()
                }
            })
        }
    }

    function focusInput() {
        editingOrigIndex = -1
        pendingKey = ""
        Qt.callLater(() => {
            taskInput.forceActiveFocus()
        })
    }

    function focusList() {
        taskInput.focus = false
        editingOrigIndex = -1
        pendingKey = ""
        Qt.callLater(() => root.forceActiveFocus())
    }

    function pushUndo() {
        let stack = undoStack.slice(-25)
        stack.push(JSON.parse(JSON.stringify(todos)))
        undoStack = stack
    }

    function popUndo() {
        if (undoStack.length === 0) return
        let stack = undoStack.slice()
        let prev = stack.pop()
        undoStack = stack
        todos = prev
        saveTodos()
    }

    function saveTodos() {
        let json = JSON.stringify(todos)
        saveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"",
            "--", stateFile, json
        ]
        saveProc.running = false
        saveProc.running = true
    }

    function addTodo(label) {
        let clean = label.trim()
        if (clean === "") return
        pushUndo()
        let copy = todos.slice()
        copy.unshift({ id: Date.now(), text: clean, done: false })
        todos = copy
        filterMode = 0
        selectedIndex = 0
        saveTodos()
        todoList.positionViewAtIndex(0, ListView.Contain)
    }

    function startEditSelected() {
        if (filteredTodos.length === 0 || selectedIndex < 0 || selectedIndex >= filteredTodos.length) return
        editingOrigIndex = filteredTodos[selectedIndex].origIndex
    }

    function commitEditText(newText) {
        if (editingOrigIndex < 0 || editingOrigIndex >= todos.length) {
            focusList()
            return
        }
        let clean = newText.trim()
        if (clean !== "") {
            pushUndo()
            let copy = todos.slice()
            let updated = Object.assign({}, copy[editingOrigIndex])
            updated.text = clean
            copy[editingOrigIndex] = updated
            todos = copy
            saveTodos()
        }
        focusList()
    }

    function toggleSelected() {
        if (filteredTodos.length === 0 || selectedIndex < 0 || selectedIndex >= filteredTodos.length) return
        pushUndo()
        let orig = filteredTodos[selectedIndex].origIndex
        let copy = todos.slice()
        let updated = Object.assign({}, copy[orig])
        updated.done = !updated.done
        copy[orig] = updated
        todos = copy
        saveTodos()
    }

    function replaceSelectedStatusChar(ch) {
        if (filteredTodos.length === 0 || selectedIndex < 0 || selectedIndex >= filteredTodos.length) return
        if (ch === "x" || ch === "X" || ch === "1") {
            pushUndo()
            let orig = filteredTodos[selectedIndex].origIndex
            let copy = todos.slice()
            let updated = Object.assign({}, copy[orig])
            updated.done = true
            copy[orig] = updated
            todos = copy
            saveTodos()
        } else if (ch === " " || ch === "0") {
            pushUndo()
            let orig = filteredTodos[selectedIndex].origIndex
            let copy = todos.slice()
            let updated = Object.assign({}, copy[orig])
            updated.done = false
            copy[orig] = updated
            todos = copy
            saveTodos()
        }
    }

    function deleteSelected() {
        if (filteredTodos.length === 0 || selectedIndex < 0 || selectedIndex >= filteredTodos.length) return
        pushUndo()
        let orig = filteredTodos[selectedIndex].origIndex
        yankedTodo = Object.assign({}, todos[orig])
        let copy = todos.slice()
        copy.splice(orig, 1)
        todos = copy
        saveTodos()
    }

    function yankSelected() {
        if (filteredTodos.length === 0 || selectedIndex < 0 || selectedIndex >= filteredTodos.length) return
        yankedTodo = Object.assign({}, filteredTodos[selectedIndex].item)
    }

    function pasteBelow() {
        if (!yankedTodo) return
        pushUndo()
        let copy = todos.slice()
        let insertAt = 0
        if (filteredTodos.length > 0 && selectedIndex >= 0 && selectedIndex < filteredTodos.length) {
            insertAt = Math.min(copy.length, filteredTodos[selectedIndex].origIndex + 1)
        }
        copy.splice(insertAt, 0, {
            id: Date.now() + Math.floor(Math.random() * 1000),
            text: yankedTodo.text,
            done: yankedTodo.done
        })
        todos = copy
        saveTodos()
    }

    function moveTaskOrder(delta) {
        if (filteredTodos.length < 2 || selectedIndex < 0 || selectedIndex >= filteredTodos.length) return
        let curEntry = filteredTodos[selectedIndex]
        let targetFilteredIdx = selectedIndex + delta
        if (targetFilteredIdx < 0 || targetFilteredIdx >= filteredTodos.length) return

        pushUndo()
        let targetOrig = filteredTodos[targetFilteredIdx].origIndex
        let copy = todos.slice()
        let moving = copy.splice(curEntry.origIndex, 1)[0]
        let adjustedTarget = targetOrig > curEntry.origIndex ? targetOrig - 1 : targetOrig
        if (delta > 0) adjustedTarget = Math.min(copy.length, adjustedTarget + 1)
        copy.splice(adjustedTarget, 0, moving)
        todos = copy
        selectedIndex = targetFilteredIdx
        saveTodos()
        todoList.positionViewAtIndex(selectedIndex, ListView.Contain)
    }

    function clearDone() {
        if (!todos.some(t => t.done)) return
        pushUndo()
        todos = todos.filter(t => !t.done)
        saveTodos()
    }

    Keys.onPressed: event => {
        if (taskInput.activeFocus || root.editingOrigIndex !== -1) return
        if (event.modifiers & Qt.AltModifier) return

        let ch = event.text

        // Pending 2-key Vim sequences: gg, dd, yy, r<char>
        if (pendingKey === "g") {
            pendingKey = ""
            if (ch === "g" && filteredTodos.length > 0) {
                selectedIndex = 0
                todoList.positionViewAtIndex(0, ListView.Contain)
                event.accepted = true
                return
            }
        } else if (pendingKey === "d") {
            pendingKey = ""
            if (ch === "d") {
                deleteSelected()
                event.accepted = true
                return
            }
        } else if (pendingKey === "y") {
            pendingKey = ""
            if (ch === "y") {
                yankSelected()
                event.accepted = true
                return
            }
        } else if (pendingKey === "r") {
            pendingKey = ""
            replaceSelectedStatusChar(ch)
            event.accepted = true
            return
        }

        if (ch === "g" || ch === "d" || ch === "y" || ch === "r") {
            pendingKey = ch
            event.accepted = true
            return
        }

        // Shift+J / Shift+K reorders tasks in list
        if ((event.modifiers & Qt.ShiftModifier) && (event.key === Qt.Key_J || event.key === Qt.Key_Down)) {
            moveTaskOrder(1)
            event.accepted = true
            return
        } else if ((event.modifiers & Qt.ShiftModifier) && (event.key === Qt.Key_K || event.key === Qt.Key_Up)) {
            moveTaskOrder(-1)
            event.accepted = true
            return
        }

        if (event.key === Qt.Key_I || event.key === Qt.Key_A || event.key === Qt.Key_O || event.key === Qt.Key_Plus || ch === "i" || ch === "o") {
            focusInput()
            event.accepted = true
        } else if (event.key === Qt.Key_E) {
            startEditSelected()
            event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            if (filteredTodos.length > 0) {
                selectedIndex = Math.min(filteredTodos.length - 1, selectedIndex + 1)
                todoList.positionViewAtIndex(selectedIndex, ListView.Contain)
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            if (filteredTodos.length > 0) {
                selectedIndex = Math.max(0, selectedIndex - 1)
                todoList.positionViewAtIndex(selectedIndex, ListView.Contain)
            }
            event.accepted = true
        } else if (ch === "0") {
            if (filteredTodos.length > 0) {
                selectedIndex = 0
                todoList.positionViewAtIndex(0, ListView.Contain)
            }
            event.accepted = true
        } else if (ch === "$" || ch === "G") {
            if (filteredTodos.length > 0) {
                selectedIndex = filteredTodos.length - 1
                todoList.positionViewAtIndex(selectedIndex, ListView.Contain)
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
            filterMode = (filterMode + 2) % 3
            event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
            filterMode = (filterMode + 1) % 3
            event.accepted = true
        } else if (ch === "p") {
            pasteBelow()
            event.accepted = true
        } else if (ch === "u") {
            popUndo()
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            toggleSelected()
            event.accepted = true
        } else if (event.key === Qt.Key_X || event.key === Qt.Key_Delete) {
            deleteSelected()
            event.accepted = true
        } else if (event.key === Qt.Key_C) {
            clearDone()
            event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
            root.returnFocus()
            event.accepted = true
        }
    }

    Process {
        id: loadProc
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null || echo '[]'", "--", root.stateFile]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let parsed = JSON.parse(text.trim())
                    if (Array.isArray(parsed)) root.todos = parsed
                } catch (e) {
                    root.todos = []
                }
            }
        }
    }

    Process {
        id: saveProc
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // Progress Summary Bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            Layout.maximumHeight: 34
            radius: 10
            color: "#242933"
            border.width: 1
            border.color: "#3b4252"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                Text {
                    text: root.pendingKey ? ("-- " + root.pendingKey + " --") : "TASKS"
                    color: root.pendingKey ? "#ebcb8b" : "#88c0d0"
                    font.family: root.appFont
                    font.pixelSize: 11
                    font.bold: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 6
                    radius: 3
                    color: "#3b4252"

                    Rectangle {
                        width: parent.width * root.completionRatio
                        height: parent.height
                        radius: 3
                        color: root.completionRatio >= 1.0 ? "#a3be8c" : "#88c0d0"
                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                }

                Text {
                    text: root.doneCount + "/" + root.totalCount
                    color: "#d8dee9"
                    font.family: root.appFont
                    font.pixelSize: 11
                    font.bold: true
                }
            }
        }

        // New Task Input Row
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 42
            Layout.maximumHeight: 42
            radius: 11
            color: "#242933"
            border.width: taskInput.activeFocus ? 2 : 1
            border.color: taskInput.activeFocus ? "#a3be8c" : "#3b4252"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 10

                Text {
                    text: "󰄬"
                    color: "#a3be8c"
                    font.family: root.appFont
                    font.pixelSize: 15
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Press 'i' or 'o' to add a new task..."
                        color: "#7b88a1"
                        font.family: root.appFont
                        font.pixelSize: 12
                        visible: taskInput.text.length === 0
                    }

                    TextInput {
                        id: taskInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#eceff4"
                        selectionColor: "#5e81ac"
                        font.family: root.appFont
                        font.pixelSize: 12
                        clip: true

                        Keys.onReturnPressed: event => {
                            root.addTodo(taskInput.text)
                            taskInput.text = ""
                            root.focusList()
                            event.accepted = true
                        }
                        Keys.onEscapePressed: event => {
                            taskInput.text = ""
                            root.focusList()
                            event.accepted = true
                        }
                    }
                }
            }
        }

        // Filter Pills & Clear Completed
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            Layout.maximumHeight: 32
            spacing: 8

            Repeater {
                model: ["All", "Active", "Done"]

                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: pillTxt.implicitWidth + 22
                    radius: 8
                    readonly property bool activePill: root.filterMode === index
                    color: activePill ? "#a3be8c" : "#3b4252"

                    Text {
                        id: pillTxt
                        anchors.centerIn: parent
                        text: modelData
                        color: activePill ? "#242933" : "#d8dee9"
                        font.family: root.appFont
                        font.pixelSize: 11
                        font.bold: activePill
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.filterMode = index
                            root.focusList()
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: clrDoneTxt.implicitWidth + 18
                radius: 8
                visible: root.todos.some(t => t.done)
                color: clrDoneM.containsMouse ? "#bf616a" : "#3b4252"
                border.width: 1
                border.color: "#bf616a"

                Text {
                    id: clrDoneTxt
                    anchors.centerIn: parent
                    text: "Clear Done (c)"
                    color: clrDoneM.containsMouse ? "#242933" : "#eceff4"
                    font.family: root.appFont
                    font.pixelSize: 11
                }
                MouseArea {
                    id: clrDoneM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.clearDone()
                        root.focusList()
                    }
                }
            }
        }

        // Task List
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                text: "No tasks in this view"
                color: "#5c677d"
                font.family: root.appFont
                font.pixelSize: 12
                visible: root.filteredTodos.length === 0
            }

            ListView {
                id: todoList
                anchors.fill: parent
                clip: true
                spacing: 8
                model: root.filteredTodos
                visible: root.filteredTodos.length > 0

                delegate: Rectangle {
                    id: todoDelegate
                    width: ListView.view.width
                    height: 46
                    radius: 11
                    readonly property bool isEditingThis: root.editingOrigIndex === modelData.origIndex
                    readonly property bool isSel: index === root.selectedIndex && !taskInput.activeFocus && !isEditingThis
                    color: isSel ? "#434c5e" : "#3b4252"
                    border.width: (isSel || isEditingThis) ? 2 : 1
                    border.color: isEditingThis ? "#88c0d0" : (isSel ? "#a3be8c" : "#4c566a")

                    onIsEditingThisChanged: {
                        if (isEditingThis) {
                            editTodoInput.text = modelData.item.text
                            Qt.callLater(() => {
                                editTodoInput.forceActiveFocus()
                                editTodoInput.selectAll()
                            })
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 12

                        Text {
                            text: modelData.item.done ? "󰄲" : "󰄱"
                            color: modelData.item.done ? "#a3be8c" : "#8f9bb3"
                            font.family: root.appFont
                            font.pixelSize: 16
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: !todoDelegate.isEditingThis
                            text: modelData.item.text
                            color: modelData.item.done ? "#7b88a1" : "#eceff4"
                            font.family: root.appFont
                            font.pixelSize: 12
                            font.strikeout: modelData.item.done
                            elide: Text.ElideRight
                        }

                        TextInput {
                            id: editTodoInput
                            Layout.fillWidth: true
                            visible: todoDelegate.isEditingThis
                            enabled: todoDelegate.isEditingThis
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#eceff4"
                            selectionColor: "#5e81ac"
                            font.family: root.appFont
                            font.pixelSize: 12
                            clip: true

                            Keys.onReturnPressed: event => {
                                root.commitEditText(editTodoInput.text)
                                event.accepted = true
                            }
                            Keys.onEscapePressed: event => {
                                root.focusList()
                                event.accepted = true
                            }
                        }

                        Rectangle {
                            width: 24
                            height: 24
                            radius: 6
                            visible: !todoDelegate.isEditingThis
                            color: delTodoM.containsMouse ? "#bf616a" : "#242933"

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: delTodoM.containsMouse ? "#242933" : "#d8dee9"
                                font.family: root.appFont
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: delTodoM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedIndex = index
                                    root.deleteSelected()
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.rightMargin: 36
                        visible: !todoDelegate.isEditingThis
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selectedIndex = index
                            root.toggleSelected()
                            root.focusList()
                        }
                    }
                }
            }
        }

        // Vim Keybind Hint Footer
        Text {
            Layout.fillWidth: true
            text: "jk/gg/G: move • Shift+jk: reorder • e: edit • dd/yy/p/u: edit • rx/r : mark"
            color: "#7b88a1"
            font.family: root.appFont
            font.pixelSize: 10
            elide: Text.ElideRight
        }
    }
}
