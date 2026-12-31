import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

FocusScope {
    id: root

    property string appFont: "FiraCode Nerd Font"

    // Color palette


    signal returnFocus()
    signal requestClose()

    readonly property string stateFile: Quickshell.env("HOME") + "/.config/quickshell/state/notes.json"
    readonly property string tempNoteFile: Quickshell.env("HOME") + "/.cache/quickshell/quickshell-note-edit.md"
    property var notes: []
    property int selectedIndex: -1
    property int newTypeIdx: 0 // 0: Text, 1: Checklist, 2: Code

    property string vimMode: "NORMAL" // "NORMAL", "INSERT", or "VISUAL"
    property int visualAnchor: -1
    property bool previewMode: false
    property bool fullscreenMode: false
    property string pendingKey: ""
    property string yankLine: ""
    property var undoStack: []
    property bool internalTextUpdate: false

    readonly property var filteredNotes: {
        let q = searchInput.text.toLowerCase().trim()
        let list = notes.map((n, idx) => ({ item: n, origIndex: idx }))
        list.sort((a, b) => (b.item.pinned ? 1 : 0) - (a.item.pinned ? 1 : 0))
        if (q === "") return list
        return list.filter(entry =>
            entry.item.title.toLowerCase().includes(q) ||
            entry.item.content.toLowerCase().includes(q)
        )
    }

    readonly property var currentNote: (selectedIndex >= 0 && selectedIndex < notes.length) ? notes[selectedIndex] : null
    readonly property bool isTextEditing: searchInput.activeFocus || titleEditor.activeFocus || (bodyEditor.activeFocus && root.vimMode === "INSERT")

    readonly property color modeAccent: {
        if (root.previewMode) return "#b48ead"
        if (root.vimMode === "VISUAL") return "#ebcb8b"
        if (root.vimMode === "INSERT") return "#a3be8c"
        return "#88c0d0"
    }

    readonly property string modeLabel: {
        if (root.previewMode) return "PREVIEW"
        if (root.vimMode === "VISUAL") return "VISUAL"
        if (root.vimMode === "INSERT") return "INSERT"
        return "NORMAL"
    }

    readonly property var bottomKeychips: {
        if (root.previewMode) {
            return [
                { key: "j/k", desc: "scroll" },
                { key: "O", desc: "nvim" },
                { key: "f", desc: "full" },
                { key: "m/i/Esc", desc: "edit" }
            ]
        }
        if (root.vimMode === "VISUAL") {
            return [
                { key: "hjkl/wbe", desc: "select" },
                { key: "y", desc: "yank" },
                { key: "d", desc: "del" },
                { key: "p", desc: "paste" },
                { key: "v/Esc", desc: "normal" }
            ]
        }
        if (root.vimMode === "INSERT") {
            return [
                { key: "Esc", desc: "normal" }
            ]
        }
        return [
            { key: "hjkl/gg/G", desc: "move" },
            { key: "i/a/o", desc: "insert" },
            { key: "v", desc: "visual" },
            { key: "r", desc: "replace" },
            { key: "O", desc: "nvim" },
            { key: "f", desc: "full" },
            { key: "m", desc: "md" }
        ]
    }

    function formatToday() {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let d = new Date()
        return d.getDate() + " " + months[d.getMonth()]
    }

    function accentForType(t) {
        if (t === "code") return "#bf616a"
        if (t === "checklist") return "#a3be8c"
        return "#88c0d0"
    }

    function glyphForType(t) {
        if (t === "code") return "󰅩"
        if (t === "checklist") return "󰄲"
        return "󰎞"
    }

    function saveNotes() {
        let json = JSON.stringify(notes)
        saveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"",
            "--", stateFile, json
        ]
        saveProc.running = false
        saveProc.running = true
    }

    function openCurrentNoteInNeovim() {
        if (root.selectedIndex < 0 || root.selectedIndex >= root.notes.length) return
        let targetIdx = root.selectedIndex
        let contentStr = root.notes[targetIdx].content || ""

        let cmd = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" \"$(dirname \"$2\")\" && " +
            "printf '%s' \"$3\" > \"$1\" && " +
            "kitty -e nvim \"$1\" && " +
            "node -e '" +
            "const fs = require(\"fs\");" +
            "const tmp = fs.readFileSync(process.argv[1], \"utf8\");" +
            "const statePath = process.argv[2];" +
            "const idx = Number(process.argv[3]);" +
            "let arr = [];" +
            "try { arr = JSON.parse(fs.readFileSync(statePath, \"utf8\")); } catch (e) { arr = []; }" +
            "if (Array.isArray(arr) && arr[idx]) { arr[idx].content = tmp; fs.writeFileSync(statePath, JSON.stringify(arr)); }" +
            "' \"$1\" \"$2\" \"$4\"",
            "--", tempNoteFile, stateFile, contentStr, String(targetIdx)
        ]

        Quickshell.execDetached(cmd)
        root.requestClose()
    }

    function setEditorText(newText, newPos) {
        internalTextUpdate = true
        bodyEditor.text = newText
        if (newPos !== undefined) {
            bodyEditor.cursorPosition = Math.max(0, Math.min(newPos, newText.length))
        }
        bodyEditor.deselect()
        internalTextUpdate = false
    }

    function syncBodyFromEditor() {
        if (selectedIndex < 0 || selectedIndex >= notes.length) return
        let copy = notes.slice()
        let updated = Object.assign({}, copy[selectedIndex])
        updated.content = bodyEditor.text
        copy[selectedIndex] = updated
        notes = copy
        saveDebounce.restart()
    }

    function selectNoteByIndex(idx) {
        selectedIndex = idx
        vimMode = "NORMAL"
        visualAnchor = -1
        previewMode = false
        pendingKey = ""
        undoStack = []
        if (idx >= 0 && idx < notes.length) {
            setEditorText(notes[idx].content || "", 0)
        } else {
            setEditorText("", 0)
        }
    }

    function enterNormalEditor() {
        if (root.currentNote === null) return
        root.previewMode = false
        root.vimMode = "NORMAL"
        root.visualAnchor = -1
        root.pendingKey = ""
        bodyEditor.deselect()
        bodyEditor.forceActiveFocus()
    }

    function enterInsertEditor() {
        if (root.currentNote === null) return
        pushUndo()
        root.previewMode = false
        root.vimMode = "INSERT"
        root.visualAnchor = -1
        root.pendingKey = ""
        bodyEditor.deselect()
        bodyEditor.forceActiveFocus()
    }

    function enterVisualEditor() {
        if (root.currentNote === null) return
        root.previewMode = false
        root.vimMode = "VISUAL"
        root.pendingKey = ""
        root.visualAnchor = bodyEditor.cursorPosition
        bodyEditor.forceActiveFocus()
        updateVisualSelection()
    }

    function updateVisualSelection() {
        if (root.vimMode !== "VISUAL" || root.visualAnchor < 0) {
            bodyEditor.deselect()
            return
        }
        let pos = bodyEditor.cursorPosition
        let endPos = pos >= root.visualAnchor ? Math.min(bodyEditor.text.length, pos + 1) : pos
        bodyEditor.select(root.visualAnchor, endPos)
    }

    function getVisualRange() {
        let pos = bodyEditor.cursorPosition
        let anchor = root.visualAnchor >= 0 ? root.visualAnchor : pos
        let start = Math.min(anchor, pos)
        let end = pos >= anchor ? Math.min(bodyEditor.text.length, pos + 1) : anchor
        return { start: start, end: Math.max(start, end) }
    }

    function toggleFullscreen() {
        root.fullscreenMode = !root.fullscreenMode
        if (root.currentNote !== null && !root.previewMode) {
            Qt.callLater(() => {
                bodyEditor.forceActiveFocus()
                if (root.vimMode === "VISUAL") updateVisualSelection()
            })
        } else {
            Qt.callLater(() => root.forceActiveFocus())
        }
    }

    function startNewNote() {
        selectNoteByIndex(-1)
        newTypeIdx = 0
        root.forceActiveFocus()
    }

    function createNote(noteType) {
        let starterTitle = noteType === "code" ? "Snippet" : (noteType === "checklist" ? "Checklist" : "Untitled Note")
        let starterBody = noteType === "checklist" ? "- [ ] First item\n- [ ] Second item" : ""
        let copy = notes.slice()
        copy.unshift({
            id: Date.now(),
            title: starterTitle,
            content: starterBody,
            type: noteType,
            date: formatToday(),
            pinned: false
        })
        notes = copy
        selectNoteByIndex(0)
        saveNotes()
        titleEditor.forceActiveFocus()
    }

    function updateCurrent(field, val) {
        if (selectedIndex < 0 || selectedIndex >= notes.length) return
        let copy = notes.slice()
        let updated = Object.assign({}, copy[selectedIndex])
        updated[field] = val
        copy[selectedIndex] = updated
        notes = copy
        saveDebounce.restart()
    }

    function togglePin(origIdx) {
        if (origIdx < 0 || origIdx >= notes.length) return
        let copy = notes.slice()
        let updated = Object.assign({}, copy[origIdx])
        updated.pinned = !updated.pinned
        copy[origIdx] = updated
        notes = copy
        saveNotes()
    }

    function deleteCurrent() {
        if (selectedIndex < 0 || selectedIndex >= notes.length) return
        let copy = notes.slice()
        copy.splice(selectedIndex, 1)
        notes = copy
        selectNoteByIndex(-1)
        saveNotes()
        root.forceActiveFocus()
    }

    function moveListSelection(delta) {
        if (filteredNotes.length === 0) return
        let curPos = filteredNotes.findIndex(e => e.origIndex === selectedIndex)
        let nextPos = curPos < 0 ? 0 : Math.max(0, Math.min(filteredNotes.length - 1, curPos + delta))
        selectNoteByIndex(filteredNotes[nextPos].origIndex)
        notesList.positionViewAtIndex(nextPos, ListView.Contain)
    }

    function pushUndo() {
        let stack = undoStack.slice(-25)
        stack.push({ text: bodyEditor.text, pos: bodyEditor.cursorPosition })
        undoStack = stack
    }

    function popUndo() {
        if (undoStack.length === 0) return
        let stack = undoStack.slice()
        let prev = stack.pop()
        undoStack = stack
        setEditorText(prev.text, prev.pos)
        syncBodyFromEditor()
    }

    function lineBounds(txt, pos) {
        let start = txt.lastIndexOf("\n", Math.max(0, pos - 1))
        start = (start === -1) ? 0 : start + 1
        let end = txt.indexOf("\n", pos)
        if (end === -1) end = txt.length
        return { start: start, end: end }
    }

    function handleBodyVimKey(event) {
        if (event.key === Qt.Key_Escape) {
            if (root.vimMode === "VISUAL") {
                root.vimMode = "NORMAL"
                root.visualAnchor = -1
                root.pendingKey = ""
                bodyEditor.deselect()
                bodyEditor.forceActiveFocus()
                event.accepted = true
                return
            } else if (root.vimMode === "INSERT") {
                root.vimMode = "NORMAL"
                root.pendingKey = ""
                if (bodyEditor.cursorPosition > 0 && bodyEditor.text[bodyEditor.cursorPosition - 1] !== "\n") {
                    bodyEditor.cursorPosition -= 1
                }
                bodyEditor.forceActiveFocus()
                event.accepted = true
                return
            } else {
                bodyEditor.focus = false
                root.returnFocus()
                event.accepted = true
                return
            }
        }

        if (root.vimMode === "INSERT") {
            return
        }

        let txt = bodyEditor.text
        let pos = bodyEditor.cursorPosition
        let bounds = lineBounds(txt, pos)
        let col = pos - bounds.start
        let ch = event.text

        if (ch === "O" || ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_O)) {
            root.vimMode = "NORMAL"
            root.visualAnchor = -1
            bodyEditor.deselect()
            openCurrentNoteInNeovim()
            event.accepted = true
            return
        }

        if (root.vimMode === "VISUAL") {
            if (ch === "v") {
                root.vimMode = "NORMAL"
                root.visualAnchor = -1
                bodyEditor.deselect()
                event.accepted = true
                return
            } else if (root.pendingKey === "g") {
                root.pendingKey = ""
                if (ch === "g") {
                    bodyEditor.cursorPosition = 0
                    updateVisualSelection()
                    event.accepted = true
                    return
                }
            }
            if (ch === "g") {
                root.pendingKey = "g"
                event.accepted = true
                return
            }

            if (event.key === Qt.Key_H || event.key === Qt.Key_Left) {
                if (pos > 0) bodyEditor.cursorPosition = pos - 1
                updateVisualSelection()
                event.accepted = true
            } else if (event.key === Qt.Key_L || event.key === Qt.Key_Right) {
                if (pos < txt.length) bodyEditor.cursorPosition = pos + 1
                updateVisualSelection()
                event.accepted = true
            } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
                if (bounds.end < txt.length) {
                    let nextB = lineBounds(txt, bounds.end + 1)
                    bodyEditor.cursorPosition = Math.min(nextB.end, nextB.start + col)
                }
                updateVisualSelection()
                event.accepted = true
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
                if (bounds.start > 0) {
                    let prevB = lineBounds(txt, bounds.start - 1)
                    bodyEditor.cursorPosition = Math.min(prevB.end, prevB.start + col)
                }
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "0") {
                bodyEditor.cursorPosition = bounds.start
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "^") {
                let lineStr = txt.slice(bounds.start, bounds.end)
                let idx = lineStr.search(/\S/)
                bodyEditor.cursorPosition = bounds.start + (idx === -1 ? 0 : idx)
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "$") {
                bodyEditor.cursorPosition = bounds.end
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "G") {
                bodyEditor.cursorPosition = txt.length
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "w") {
                let m = txt.slice(pos).match(/^\S+\s*|^\s+/)
                bodyEditor.cursorPosition = Math.min(txt.length, pos + (m ? m[0].length : 1))
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "b") {
                let m = txt.slice(0, pos).match(/\S+\s*$|\s+$/)
                bodyEditor.cursorPosition = Math.max(0, pos - (m ? m[0].length : 1))
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "e") {
                let m = txt.slice(pos + 1).match(/^\s*\S+/)
                bodyEditor.cursorPosition = Math.min(txt.length, pos + (m ? m[0].length : 0))
                updateVisualSelection()
                event.accepted = true
            } else if (ch === "y") {
                let rng = getVisualRange()
                if (rng.end > rng.start) root.yankLine = txt.slice(rng.start, rng.end)
                root.vimMode = "NORMAL"
                root.visualAnchor = -1
                bodyEditor.deselect()
                event.accepted = true
            } else if (ch === "d" || ch === "x") {
                let rng = getVisualRange()
                if (rng.end > rng.start) {
                    pushUndo()
                    root.yankLine = txt.slice(rng.start, rng.end)
                    let nextTxt = txt.slice(0, rng.start) + txt.slice(rng.end)
                    root.vimMode = "NORMAL"
                    root.visualAnchor = -1
                    setEditorText(nextTxt, rng.start)
                    syncBodyFromEditor()
                } else {
                    root.vimMode = "NORMAL"
                    root.visualAnchor = -1
                    bodyEditor.deselect()
                }
                event.accepted = true
            } else if (ch === "p") {
                let rng = getVisualRange()
                if (root.yankLine.length > 0 && rng.end > rng.start) {
                    pushUndo()
                    let nextTxt = txt.slice(0, rng.start) + root.yankLine + txt.slice(rng.end)
                    root.vimMode = "NORMAL"
                    root.visualAnchor = -1
                    setEditorText(nextTxt, rng.start + root.yankLine.length)
                    syncBodyFromEditor()
                }
                event.accepted = true
            } else {
                event.accepted = true
            }
            return
        }

        if (root.pendingKey === "r") {
            root.pendingKey = ""
            if (ch && ch.length === 1 && event.key !== Qt.Key_Escape) {
                pushUndo()
                let nextTxt = pos < bounds.end
                    ? (txt.slice(0, pos) + ch + txt.slice(pos + 1))
                    : (txt.slice(0, pos) + ch + txt.slice(pos))
                setEditorText(nextTxt, pos)
                syncBodyFromEditor()
            }
            event.accepted = true
            return
        } else if (root.pendingKey === "g") {
            root.pendingKey = ""
            if (ch === "g") {
                bodyEditor.cursorPosition = 0
                event.accepted = true
                return
            }
        } else if (root.pendingKey === "d") {
            root.pendingKey = ""
            if (ch === "d") {
                pushUndo()
                root.yankLine = txt.slice(bounds.start, bounds.end)
                let delEnd = bounds.end < txt.length ? bounds.end + 1 : bounds.end
                let delStart = (delEnd === txt.length && bounds.start > 0) ? bounds.start - 1 : bounds.start
                let nextTxt = txt.slice(0, delStart) + txt.slice(delEnd)
                setEditorText(nextTxt, delStart)
                syncBodyFromEditor()
                event.accepted = true
                return
            }
        } else if (root.pendingKey === "y") {
            root.pendingKey = ""
            if (ch === "y") {
                root.yankLine = txt.slice(bounds.start, bounds.end)
                event.accepted = true
                return
            }
        }

        if (ch === "g" || ch === "d" || ch === "y" || ch === "r") {
            root.pendingKey = ch
            event.accepted = true
            return
        }

        if (event.key === Qt.Key_H || event.key === Qt.Key_Left) {
            if (pos > bounds.start) bodyEditor.cursorPosition = pos - 1
            event.accepted = true
        } else if (event.key === Qt.Key_L || event.key === Qt.Key_Right) {
            if (pos < bounds.end) bodyEditor.cursorPosition = pos + 1
            event.accepted = true
        } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
            if (bounds.end < txt.length) {
                let nextB = lineBounds(txt, bounds.end + 1)
                bodyEditor.cursorPosition = Math.min(nextB.end, nextB.start + col)
            }
            event.accepted = true
        } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
            if (bounds.start > 0) {
                let prevB = lineBounds(txt, bounds.start - 1)
                bodyEditor.cursorPosition = Math.min(prevB.end, prevB.start + col)
            }
            event.accepted = true
        } else if (ch === "0") {
            bodyEditor.cursorPosition = bounds.start
            event.accepted = true
        } else if (ch === "^") {
            let lineStr = txt.slice(bounds.start, bounds.end)
            let idx = lineStr.search(/\S/)
            bodyEditor.cursorPosition = bounds.start + (idx === -1 ? 0 : idx)
            event.accepted = true
        } else if (ch === "$") {
            bodyEditor.cursorPosition = bounds.end
            event.accepted = true
        } else if (ch === "G") {
            bodyEditor.cursorPosition = txt.length
            event.accepted = true
        } else if (ch === "w") {
            let m = txt.slice(pos).match(/^\S+\s*|^\s+/)
            bodyEditor.cursorPosition = Math.min(txt.length, pos + (m ? m[0].length : 1))
            event.accepted = true
        } else if (ch === "b") {
            let m = txt.slice(0, pos).match(/\S+\s*$|\s+$/)
            bodyEditor.cursorPosition = Math.max(0, pos - (m ? m[0].length : 1))
            event.accepted = true
        } else if (ch === "e") {
            let m = txt.slice(pos + 1).match(/^\s*\S+/)
            bodyEditor.cursorPosition = Math.min(txt.length, pos + (m ? m[0].length : 0))
            event.accepted = true
        } else if (ch === "v") {
            enterVisualEditor()
            event.accepted = true
        } else if (ch === "i") {
            enterInsertEditor()
            event.accepted = true
        } else if (ch === "a") {
            let target = pos < bounds.end ? pos + 1 : pos
            enterInsertEditor()
            bodyEditor.cursorPosition = target
            event.accepted = true
        } else if (ch === "I") {
            let lineStr = txt.slice(bounds.start, bounds.end)
            let idx = lineStr.search(/\S/)
            let target = bounds.start + (idx === -1 ? 0 : idx)
            enterInsertEditor()
            bodyEditor.cursorPosition = target
            event.accepted = true
        } else if (ch === "A") {
            let target = bounds.end
            enterInsertEditor()
            bodyEditor.cursorPosition = target
            event.accepted = true
        } else if (ch === "o") {
            pushUndo()
            let nextTxt = txt.slice(0, bounds.end) + "\n" + txt.slice(bounds.end)
            setEditorText(nextTxt, bounds.end + 1)
            root.vimMode = "INSERT"
            syncBodyFromEditor()
            event.accepted = true
        } else if (ch === "x") {
            if (pos < bounds.end) {
                pushUndo()
                let nextTxt = txt.slice(0, pos) + txt.slice(pos + 1)
                setEditorText(nextTxt, pos)
                syncBodyFromEditor()
            }
            event.accepted = true
        } else if (ch === "p") {
            if (root.yankLine.length > 0) {
                pushUndo()
                let nextTxt = txt.slice(0, bounds.end) + "\n" + root.yankLine + txt.slice(bounds.end)
                setEditorText(nextTxt, bounds.end + 1)
                syncBodyFromEditor()
            }
            event.accepted = true
        } else if (ch === "u") {
            popUndo()
            event.accepted = true
        } else if (ch === "m") {
            root.previewMode = !root.previewMode
            if (root.previewMode) {
                bodyEditor.focus = false
                root.forceActiveFocus()
            } else {
                enterNormalEditor()
            }
            event.accepted = true
        } else if (ch === "f") {
            toggleFullscreen()
            event.accepted = true
        } else {
            event.accepted = true
        }
    }

    function renderMarkdown(md) {
        if (!md || md.trim() === "") {
            return "<span style='color:#7b88a1;'>Empty note. Press <b>i</b> to write or <b>m</b> to preview.</span>"
        }
        let lines = md.split("\n")
        let out = []
        let inCode = false

        for (let i = 0; i < lines.length; i++) {
            let raw = lines[i]
            let esc = raw.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")

            if (esc.trim().indexOf("```") === 0) {
                inCode = !inCode
                out.push(inCode
                    ? "<div style='background:#1e222a;padding:8px;border-radius:8px;color:#88c0d0;margin:4px 0;'>"
                    : "</div>")
                continue
            }
            if (inCode) {
                out.push("<div>" + esc + "</div>")
                continue
            }

            esc = esc.replace(/`([^`]+)`/g, "<span style='background:#3b4252;color:#88c0d0;padding:1px 4px;border-radius:4px;'>$1</span>")
            esc = esc.replace(/\*\*([^*]+)\*\*/g, "<b style='color:#eceff4;'>$1</b>")
            esc = esc.replace(/\*([^*]+)\*/g, "<i style='color:#d8dee9;'>$1</i>")

            if (esc.indexOf("### ") === 0) {
                out.push("<div style='font-size:13px;font-weight:bold;color:#81a1c1;margin-top:8px;'>" + esc.slice(4) + "</div>")
            } else if (esc.indexOf("## ") === 0) {
                out.push("<div style='font-size:15px;font-weight:bold;color:#88c0d0;margin-top:9px;'>" + esc.slice(3) + "</div>")
            } else if (esc.indexOf("# ") === 0) {
                out.push("<div style='font-size:17px;font-weight:bold;color:#8fbcbb;margin-top:6px;margin-bottom:4px;'>" + esc.slice(2) + "</div>")
            } else if (esc.indexOf("&gt; ") === 0) {
                out.push("<div style='border-left:3px solid #88c0d0;padding-left:8px;color:#8f9bb3;font-style:italic;margin:4px 0;'>" + esc.slice(5) + "</div>")
            } else if (/^\s*-\s+\[x\]\s+/i.test(esc)) {
                let indent = esc.match(/^\s*/)[0].length * 8
                let body = esc.replace(/^\s*-\s+\[x\]\s+/i, "")
                out.push("<div style='margin-left:" + indent + "px;color:#a3be8c;'>☑ <s>" + body + "</s></div>")
            } else if (/^\s*-\s+\[\s\]\s+/.test(esc)) {
                let indent = esc.match(/^\s*/)[0].length * 8
                let body = esc.replace(/^\s*-\s+\[\s\]\s+/, "")
                out.push("<div style='margin-left:" + indent + "px;color:#d8dee9;'>☐ " + body + "</div>")
            } else if (/^\s*[-*]\s+/.test(esc)) {
                let indent = esc.match(/^\s*/)[0].length * 8
                let body = esc.replace(/^\s*[-*]\s+/, "")
                out.push("<div style='margin-left:" + indent + "px;color:#d8dee9;'><span style='color:#b48ead;'>•</span> " + body + "</div>")
            } else if (esc.trim() === "") {
                out.push("<div style='height:6px;'></div>")
            } else {
                out.push("<div style='color:#d8dee9;'>" + esc + "</div>")
            }
        }
        return out.join("")
    }

    Keys.onPressed: event => {
        if (searchInput.activeFocus || titleEditor.activeFocus || bodyEditor.activeFocus) return
        if (event.modifiers & Qt.AltModifier) return

        let ch = event.text
        if ((ch === "O" || ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_O)) && root.currentNote !== null) {
            openCurrentNoteInNeovim()
            event.accepted = true
            return
        }

        if (root.previewMode && root.currentNote !== null) {
            if (event.key === Qt.Key_M || event.key === Qt.Key_I || event.key === Qt.Key_Escape) {
                if (event.key === Qt.Key_I) enterInsertEditor()
                else enterNormalEditor()
                event.accepted = true
                return
            } else if (event.key === Qt.Key_F) {
                toggleFullscreen()
                event.accepted = true
                return
            } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
                previewFlick.contentY = Math.min(Math.max(0, previewFlick.contentHeight - previewFlick.height), previewFlick.contentY + 36)
                event.accepted = true
                return
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
                previewFlick.contentY = Math.max(0, previewFlick.contentY - 36)
                event.accepted = true
                return
            }
        }

        if (event.key === Qt.Key_Slash) {
            searchInput.forceActiveFocus()
            event.accepted = true
        } else if (event.key === Qt.Key_F) {
            toggleFullscreen()
            event.accepted = true
        } else if (event.key === Qt.Key_N || event.key === Qt.Key_Plus) {
            startNewNote()
            event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            moveListSelection(1)
            event.accepted = true
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            moveListSelection(-1)
            event.accepted = true
        } else if (currentNote === null) {
            if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                newTypeIdx = (newTypeIdx + 2) % 3
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                newTypeIdx = (newTypeIdx + 1) % 3
                event.accepted = true
            } else if (event.key === Qt.Key_1) {
                createNote("text"); event.accepted = true
            } else if (event.key === Qt.Key_2) {
                createNote("checklist"); event.accepted = true
            } else if (event.key === Qt.Key_3) {
                createNote("code"); event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                let types = ["text", "checklist", "code"]
                createNote(types[newTypeIdx])
                event.accepted = true
            }
        } else {
            if (event.key === Qt.Key_M) {
                root.previewMode = !root.previewMode
                if (!root.previewMode) enterNormalEditor()
                event.accepted = true
            } else if (event.key === Qt.Key_V) {
                enterVisualEditor()
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_L || event.key === Qt.Key_Right) {
                enterNormalEditor()
                event.accepted = true
            } else if (event.key === Qt.Key_I) {
                enterInsertEditor()
                event.accepted = true
            } else if (event.key === Qt.Key_E) {
                titleEditor.forceActiveFocus()
                event.accepted = true
            } else if (event.key === Qt.Key_P) {
                togglePin(selectedIndex)
                event.accepted = true
            } else if (event.key === Qt.Key_D || event.key === Qt.Key_Delete) {
                deleteCurrent()
                event.accepted = true
            }
        }
    }

    Timer {
        id: saveDebounce
        interval: 400
        repeat: false
        onTriggered: root.saveNotes()
    }

    Process {
        id: loadProc
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null || echo '[]'", "--", root.stateFile]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let parsed = JSON.parse(text.trim())
                    if (Array.isArray(parsed)) root.notes = parsed
                } catch (e) {
                    root.notes = []
                }
            }
        }
    }

    Process {
        id: saveProc
    }

    RowLayout {
        anchors.fill: parent
        spacing: root.fullscreenMode ? 0 : 14

        // =========================================================
        // LEFT COLUMN: SEARCH + NOTE CARDS LIST (Hidden in Fullscreen)
        // =========================================================
        ColumnLayout {
            visible: !root.fullscreenMode
            Layout.preferredWidth: root.fullscreenMode ? 0 : 250
            Layout.minimumWidth: root.fullscreenMode ? 0 : 250
            Layout.maximumWidth: root.fullscreenMode ? 0 : 250
            Layout.fillHeight: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                Layout.minimumHeight: 38
                Layout.maximumHeight: 38
                radius: 10
                color: "#242933"
                border.width: searchInput.activeFocus ? 2 : 1
                border.color: searchInput.activeFocus ? "#b48ead" : "#3b4252"

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search notes (/)"
                        color: "#7b88a1"
                        font.family: root.appFont
                        font.pixelSize: 12
                        visible: searchInput.text.length === 0
                    }

                    TextInput {
                        id: searchInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#eceff4"
                        selectionColor: "#5e81ac"
                        font.family: root.appFont
                        font.pixelSize: 12
                        clip: true

                        Keys.onEscapePressed: event => {
                            searchInput.focus = false
                            root.returnFocus()
                            event.accepted = true
                        }
                        Keys.onReturnPressed: event => {
                            searchInput.focus = false
                            root.returnFocus()
                            event.accepted = true
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: 0

                Text {
                    anchors.centerIn: parent
                    text: "No saved notes"
                    color: "#5c677d"
                    font.family: root.appFont
                    font.pixelSize: 12
                    visible: root.filteredNotes.length === 0
                }

                ListView {
                    id: notesList
                    anchors.fill: parent
                    clip: true
                    spacing: 8
                    model: root.filteredNotes
                    visible: root.filteredNotes.length > 0

                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 58
                        radius: 11
                        readonly property bool isSel: modelData.origIndex === root.selectedIndex
                        color: isSel ? "#434c5e" : (noteCardM.containsMouse ? "#3b4252" : "#353c4a")
                        border.width: isSel ? 2 : 0
                        border.color: "#b48ead"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 5
                            width: 3
                            height: 34
                            radius: 1.5
                            color: root.accentForType(modelData.item.type)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: root.glyphForType(modelData.item.type)
                                color: "#8f9bb3"
                                font.family: root.appFont
                                font.pixelSize: 13
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.item.title || "Untitled"
                                    color: "#eceff4"
                                    font.family: root.appFont
                                    font.pixelSize: 12
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: modelData.item.date || ""
                                    color: "#8f9bb3"
                                    font.family: root.appFont
                                    font.pixelSize: 10
                                }
                            }

                            Rectangle {
                                width: 24
                                height: 24
                                radius: 6
                                color: pinM.containsMouse ? "#4c566a" : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰐃"
                                    color: modelData.item.pinned ? "#eceff4" : "#5c677d"
                                    font.family: root.appFont
                                    font.pixelSize: 12
                                }
                                MouseArea {
                                    id: pinM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.togglePin(modelData.origIndex)
                                }
                            }
                        }

                        MouseArea {
                            id: noteCardM
                            anchors.fill: parent
                            anchors.rightMargin: 34
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selectNoteByIndex(modelData.origIndex)
                                root.enterNormalEditor()
                            }
                        }
                    }
                }
            }
        }

        // =========================================================
        // RIGHT COLUMN: NEW NOTE PICKER OR EDITOR CANVAS
        // =========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            radius: 14
            color: "#242933"
            border.width: 1
            border.color: root.fullscreenMode ? "#88c0d0" : "#3b4252"

            Column {
                anchors.centerIn: parent
                spacing: 14
                visible: root.currentNote === null

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "A new note (1 / 2 / 3 or Enter)"
                    color: "#d8dee9"
                    font.family: root.appFont
                    font.pixelSize: 13
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    Repeater {
                        model: [
                            { type: "text",      label: "1. Text",      icon: "󰎞" },
                            { type: "checklist", label: "2. Checklist", icon: "󰄲" },
                            { type: "code",      label: "3. Code",      icon: "󰅩" }
                        ]

                        Rectangle {
                            width: 104
                            height: 76
                            radius: 12
                            readonly property bool isKeySel: index === root.newTypeIdx && !root.isTextEditing
                            color: (typeBtnM.containsMouse || isKeySel) ? "#434c5e" : "#3b4252"
                            border.width: isKeySel ? 2 : 1
                            border.color: (typeBtnM.containsMouse || isKeySel) ? "#b48ead" : "#4c566a"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Column {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.icon
                                    color: "#eceff4"
                                    font.family: root.appFont
                                    font.pixelSize: 18
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.label
                                    color: "#d8dee9"
                                    font.family: root.appFont
                                    font.pixelSize: 11
                                }
                            }

                            MouseArea {
                                id: typeBtnM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.createNote(modelData.type)
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.fullscreenMode ? 22 : 16
                spacing: 10
                visible: root.currentNote !== null

                // Clean Top Title & Colored Action Bar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    Layout.maximumHeight: 34
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 90
                        Layout.preferredHeight: 30
                        radius: 8
                        color: titleEditor.activeFocus ? "#2e3440" : "transparent"
                        border.width: titleEditor.activeFocus ? 1 : 0
                        border.color: "#88c0d0"

                        TextInput {
                            id: titleEditor
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            verticalAlignment: TextInput.AlignVCenter
                            text: root.currentNote ? root.currentNote.title : ""
                            color: "#eceff4"
                            selectionColor: "#5e81ac"
                            font.family: root.appFont
                            font.pixelSize: root.fullscreenMode ? 16 : 14
                            font.bold: true
                            clip: true
                            onTextEdited: root.updateCurrent("title", text)

                            Keys.onReturnPressed: event => {
                                root.enterNormalEditor()
                                event.accepted = true
                            }
                            Keys.onTabPressed: event => {
                                root.enterNormalEditor()
                                event.accepted = true
                            }
                            Keys.onEscapePressed: event => {
                                root.enterNormalEditor()
                                event.accepted = true
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: nvimBtnRow.implicitWidth + 14
                        radius: 7
                        color: nvimBtnM.containsMouse ? "#a3be8c" : "#353c4a"
                        border.width: 1
                        border.color: "#a3be8c"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            id: nvimBtnRow
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                text: "nvim"
                                color: nvimBtnM.containsMouse ? "#242933" : "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 10
                            }
                            Text {
                                text: "(O)"
                                color: nvimBtnM.containsMouse ? "#242933" : "#a3be8c"
                                font.family: root.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: nvimBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openCurrentNoteInNeovim()
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: fullBtnRow.implicitWidth + 14
                        radius: 7
                        color: root.fullscreenMode ? "#88c0d0" : (fullBtnM.containsMouse ? "#434c5e" : "#353c4a")
                        border.width: 1
                        border.color: "#88c0d0"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            id: fullBtnRow
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                text: root.fullscreenMode ? "Exit" : "Full"
                                color: root.fullscreenMode ? "#242933" : "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 10
                            }
                            Text {
                                text: "(f)"
                                color: root.fullscreenMode ? "#242933" : "#88c0d0"
                                font.family: root.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: fullBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleFullscreen()
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: prevBtnRow.implicitWidth + 14
                        radius: 7
                        color: root.previewMode ? "#b48ead" : (prevBtnM.containsMouse ? "#434c5e" : "#353c4a")
                        border.width: 1
                        border.color: "#b48ead"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            id: prevBtnRow
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                text: root.previewMode ? "Edit" : "Md"
                                color: root.previewMode ? "#242933" : "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 10
                            }
                            Text {
                                text: "(m)"
                                color: root.previewMode ? "#242933" : "#b48ead"
                                font.family: root.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: prevBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.previewMode = !root.previewMode
                                if (!root.previewMode) root.enterNormalEditor()
                                else root.forceActiveFocus()
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: delBtnRow.implicitWidth + 14
                        radius: 7
                        color: delNoteM.containsMouse ? "#bf616a" : "#353c4a"
                        border.width: 1
                        border.color: "#bf616a"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            id: delBtnRow
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                text: "Del"
                                color: delNoteM.containsMouse ? "#242933" : "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 10
                            }
                            Text {
                                text: "(d)"
                                color: delNoteM.containsMouse ? "#242933" : "#bf616a"
                                font.family: root.appFont
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: delNoteM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.deleteCurrent()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    Layout.maximumHeight: 1
                    color: "#3b4252"
                }

                Flickable {
                    id: editorFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 0
                    visible: !root.previewMode
                    contentWidth: editorFlick.width
                    contentHeight: Math.max(editorFlick.height, bodyEditor.contentHeight + 20)
                    clip: true

                    TextEdit {
                        id: bodyEditor
                        width: editorFlick.width
                        height: Math.max(editorFlick.height, contentHeight)
                        text: root.currentNote ? root.currentNote.content : ""
                        color: "#d8dee9"
                        selectionColor: "#4c566a"
                        selectedTextColor: "#eceff4"
                        font.family: root.appFont
                        font.pixelSize: root.fullscreenMode ? 14 : 13
                        wrapMode: TextEdit.Wrap
                        cursorVisible: true
                        cursorDelegate: root.vimMode === "NORMAL"
                                        ? blockCursorDelegate
                                        : (root.vimMode === "VISUAL" ? visualCursorDelegate : lineCursorDelegate)

                        Component {
                            id: blockCursorDelegate
                            Rectangle {
                                width: Math.max(8, bodyEditor.font.pixelSize * 0.6)
                                height: Math.max(16, bodyEditor.cursorRectangle.height)
                                color: "#88c0d0"
                                opacity: 0.75
                                radius: 2
                            }
                        }

                        Component {
                            id: visualCursorDelegate
                            Rectangle {
                                width: Math.max(8, bodyEditor.font.pixelSize * 0.6)
                                height: Math.max(16, bodyEditor.cursorRectangle.height)
                                color: "#ebcb8b"
                                opacity: 0.8
                                radius: 2
                            }
                        }

                        Component {
                            id: lineCursorDelegate
                            Rectangle {
                                width: 2
                                height: Math.max(16, bodyEditor.cursorRectangle.height)
                                color: "#a3be8c"
                                radius: 1
                            }
                        }

                        onTextChanged: {
                            if (!root.internalTextUpdate && root.vimMode === "INSERT") {
                                root.syncBodyFromEditor()
                            }
                        }

                        Keys.onPressed: event => root.handleBodyVimKey(event)

                        MouseArea {
                            anchors.fill: parent
                            propagateComposedEvents: true
                            onPressed: mouse => {
                                if (root.vimMode !== "INSERT") {
                                    root.vimMode = "NORMAL"
                                    root.visualAnchor = -1
                                    root.pendingKey = ""
                                    bodyEditor.deselect()
                                }
                                bodyEditor.forceActiveFocus()
                                mouse.accepted = false
                            }
                        }
                    }
                }

                Flickable {
                    id: previewFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 0
                    visible: root.previewMode
                    contentWidth: previewFlick.width
                    contentHeight: previewRichText.implicitHeight + 16
                    clip: true

                    Text {
                        id: previewRichText
                        width: previewFlick.width
                        wrapMode: Text.Wrap
                        textFormat: Text.RichText
                        text: root.renderMarkdown(bodyEditor.text)
                        font.family: root.appFont
                        font.pixelSize: root.fullscreenMode ? 14 : 13
                    }
                }

                // Bottom Colored Mode & Keybinding Bar (Auto-expands when Flow wraps)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    Layout.maximumHeight: implicitHeight
                    spacing: 6

                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        height: 22
                        width: modePillTxt.implicitWidth + 14
                        radius: 6
                        color: root.modeAccent

                        Text {
                            id: modePillTxt
                            anchors.centerIn: parent
                            text: root.modeLabel + (root.pendingKey ? " (" + root.pendingKey + ")" : "")
                            color: "#242933"
                            font.family: root.appFont
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: root.bottomKeychips

                            Rectangle {
                                height: 22
                                width: chipRow.implicitWidth + 12
                                radius: 6
                                color: "#2e3440"
                                border.width: 1
                                border.color: "#3b4252"

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: modelData.key
                                        color: root.modeAccent
                                        font.family: root.appFont
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                    Text {
                                        text: modelData.desc
                                        color: "#8f9bb3"
                                        font.family: root.appFont
                                        font.pixelSize: 10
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
