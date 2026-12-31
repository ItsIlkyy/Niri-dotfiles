import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

Scope {
    id: root

    property string appFont: "FiraCode Nerd Font"

    // Color palette



    property string wallpaperDir: Quickshell.env("HOME") + "/.config/walls/"
    readonly property string stateFilePath: Quickshell.env("HOME") + "/.config/quickshell/state/current_wallpaper.txt"
    readonly property string thumbCacheDir: Quickshell.env("HOME") + "/.config/quickshell/state/wall_thumbs"

    property string currentWallpaper: ""
    property var allWallpapers: []
    property var filteredWallpapers: []
    property var videoThumbs: ({})
    property bool isOpen: false
    property int errorRetries: 0

    function isVideo(path) {
        return /\.(mp4|webm|mkv|mov)$/i.test(String(path || ""))
    }

    function toFileUrl(path) {
        if (!path || path === "") return ""
        return "file://" + path.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F")
    }

    function open() {
        if (isOpen) return
        closeAnim.stop()
        scanWallpapers()
        searchInput.text = ""
        isOpen = true
        openAnim.restart()
        searchInput.forceActiveFocus()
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

    function setWallpaper(path) {
        if (!path || path === "") return
        currentWallpaper = path
        saveStateProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1\"",
            "--", stateFilePath, path
        ]
        saveStateProc.running = false
        saveStateProc.running = true
    }

    function setRandom() {
        if (allWallpapers.length === 0) return
        let pool = allWallpapers.filter(p => p !== currentWallpaper)
        if (pool.length === 0) pool = allWallpapers
        let pick = pool[Math.floor(Math.random() * pool.length)]
        setWallpaper(pick)
    }

    function scanWallpapers() {
        scanProc.running = false
        scanProc.running = true
    }

    function filterWallpapers() {
        let q = searchInput.text.toLowerCase().trim()
        if (q === "") {
            filteredWallpapers = allWallpapers
        } else {
            filteredWallpapers = allWallpapers.filter(p => {
                let name = p.split("/").pop().toLowerCase()
                return name.includes(q)
            })
        }
        if (gridView.count > 0) {
            let activeIdx = filteredWallpapers.indexOf(currentWallpaper)
            gridView.currentIndex = activeIdx >= 0 ? activeIdx : 0
        } else {
            gridView.currentIndex = -1
        }
    }

    function moveSelection(delta) {
        let count = gridView.count
        if (count <= 0) return
        let next = gridView.currentIndex + delta
        if (next < 0) next = 0
        else if (next >= count) next = count - 1
        gridView.currentIndex = next
        gridView.positionViewAtIndex(next, GridView.Contain)
    }

    // Load saved wallpaper on startup
    Process {
        id: loadStateProc
        running: true
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null || true", "--", root.stateFilePath]
        stdout: StdioCollector {
            onStreamFinished: {
                let saved = text.trim()
                if (saved !== "") {
                    root.currentWallpaper = saved
                }
            }
        }
    }

    Process {
        id: saveStateProc
    }

    // Scan ~/.config/walls (up to 3 levels deep) for images & videos
    Process {
        id: scanProc
        running: true
        command: [
            "sh", "-c",
            "find \"$1\" -maxdepth 3 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \\) 2>/dev/null | sort",
            "--", root.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = text.trim().split("\n").filter(l => l.length > 0)
                root.allWallpapers = list
                root.filterWallpapers()
                if (list.some(p => root.isVideo(p))) {
                    thumbGenProc.running = false
                    thumbGenProc.running = true
                }
                if (root.currentWallpaper === "" && list.length > 0) {
                    root.setWallpaper(list[0])
                }
            }
        }
    }

    // Generate & cache lightweight 320x180 JPEG previews for video files (runs ffmpeg once per file)
    Process {
        id: thumbGenProc
        command: [
            "sh", "-c",
            "mkdir -p \"$1\"; " +
            "command -v ffmpeg >/dev/null 2>&1 || exit 0; " +
            "find \"$2\" -maxdepth 3 -type f \\( -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \\) 2>/dev/null | sort | " +
            "while IFS= read -r f; do " +
            "  h=$(printf '%s' \"$f\" | md5sum | cut -d' ' -f1); " +
            "  out=\"$1/$h.jpg\"; " +
            "  if [ ! -s \"$out\" ]; then " +
            "    ffmpeg -nostdin -y -loglevel error -ss 00:00:01 -i \"$f\" -frames:v 1 -vf \"scale=320:180:force_original_aspect_ratio=increase,crop=320:180\" \"$out\" >/dev/null 2>&1 || " +
            "    ffmpeg -nostdin -y -loglevel error -ss 00:00:00 -i \"$f\" -frames:v 1 -vf \"scale=320:180:force_original_aspect_ratio=increase,crop=320:180\" \"$out\" >/dev/null 2>&1 || true; " +
            "  fi; " +
            "  if [ -s \"$out\" ]; then " +
            "    printf '%s\\t%s\\n' \"$f\" \"$out\"; " +
            "  fi; " +
            "done",
            "--", root.thumbCacheDir, root.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let map = {}
                let lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    let line = lines[i]
                    let sep = line.lastIndexOf("\t")
                    if (sep > 0) {
                        let orig = line.slice(0, sep)
                        let thumb = line.slice(sep + 1).trim()
                        if (orig && thumb) map[orig] = thumb
                    }
                }
                root.videoThumbs = map
            }
        }
    }

    // =========================================================
    // 1. BACKGROUND RENDERER (Images + Live Videos)
    // =========================================================
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bgWindow
            required property var modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "#2e3440"

            property bool useLayerB: false
            property string pendingLayer: ""
            property bool targetIsVideo: false
            property bool videoActive: false

            function hideVideoIfActive() {
                if (videoActive) {
                    videoActive = false
                    videoUnloadTimer.restart()
                } else if (wallPlayer.source.toString() !== "") {
                    videoUnloadTimer.restart()
                }
            }

            function loadWallpaper(path) {
                if (!path || path === "") return
                let uri = root.toFileUrl(path)

                if (root.isVideo(path)) {
                    targetIsVideo = true
                    pendingLayer = ""
                    videoUnloadTimer.stop()

                    if (wallPlayer.source.toString() === uri) {
                        if (wallPlayer.playbackState !== MediaPlayer.PlayingState) {
                            wallPlayer.play()
                        }
                        if (wallPlayer.hasVideo) {
                            videoActive = true
                        }
                    } else {
                        wallPlayer.source = uri
                        wallPlayer.play()
                    }
                    return
                }

                // Static image: crossfade video out only once target image is Ready
                targetIsVideo = false
                if (useLayerB) {
                    if (imgA.source.toString() === uri && imgA.status === Image.Ready) {
                        pendingLayer = ""
                        useLayerB = false
                        hideVideoIfActive()
                        return
                    }
                    pendingLayer = "A"
                    imgA.source = uri
                    if (imgA.status === Image.Ready) {
                        pendingLayer = ""
                        useLayerB = false
                        hideVideoIfActive()
                    }
                } else {
                    if (imgB.source.toString() === uri && imgB.status === Image.Ready) {
                        pendingLayer = ""
                        useLayerB = true
                        hideVideoIfActive()
                        return
                    }
                    pendingLayer = "B"
                    imgB.source = uri
                    if (imgB.status === Image.Ready) {
                        pendingLayer = ""
                        useLayerB = true
                        hideVideoIfActive()
                    }
                }
            }

            Connections {
                target: root
                function onCurrentWallpaperChanged() {
                    bgWindow.loadWallpaper(root.currentWallpaper)
                }
            }

            Component.onCompleted: {
                if (root.currentWallpaper !== "") {
                    bgWindow.loadWallpaper(root.currentWallpaper)
                }
            }

            Timer {
                id: videoUnloadTimer
                interval: 480
                repeat: false
                onTriggered: {
                    if (!bgWindow.targetIsVideo) {
                        wallPlayer.stop()
                        wallPlayer.source = ""
                    }
                }
            }

            Image {
                id: imgA
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                opacity: bgWindow.useLayerB ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }

                onStatusChanged: {
                    if (bgWindow.pendingLayer === "A") {
                        if (status === Image.Ready) {
                            root.errorRetries = 0
                            bgWindow.pendingLayer = ""
                            bgWindow.useLayerB = false
                            bgWindow.hideVideoIfActive()
                        } else if (status === Image.Error) {
                            bgWindow.pendingLayer = ""
                            if (root.errorRetries < root.allWallpapers.length) {
                                root.errorRetries += 1
                                root.setRandom()
                            }
                        }
                    }
                }
            }

            Image {
                id: imgB
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                opacity: bgWindow.useLayerB ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }

                onStatusChanged: {
                    if (bgWindow.pendingLayer === "B") {
                        if (status === Image.Ready) {
                            root.errorRetries = 0
                            bgWindow.pendingLayer = ""
                            bgWindow.useLayerB = true
                            bgWindow.hideVideoIfActive()
                        } else if (status === Image.Error) {
                            bgWindow.pendingLayer = ""
                            if (root.errorRetries < root.allWallpapers.length) {
                                root.errorRetries += 1
                                root.setRandom()
                            }
                        }
                    }
                }
            }

            MediaPlayer {
                id: wallPlayer
                videoOutput: wallVideo
                loops: MediaPlayer.Infinite
                activeAudioTrack: -1
                autoPlay: true

                onMediaStatusChanged: {
                    if (!bgWindow.targetIsVideo) return
                    if (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) {
                        if (playbackState !== MediaPlayer.PlayingState) {
                            wallPlayer.play()
                        }
                        if (hasVideo) {
                            root.errorRetries = 0
                            bgWindow.videoActive = true
                        }
                    } else if (mediaStatus === MediaPlayer.InvalidMedia) {
                        bgWindow.videoActive = false
                        if (root.errorRetries < root.allWallpapers.length) {
                            root.errorRetries += 1
                            root.setRandom()
                        }
                    }
                }

                onPlaybackStateChanged: {
                    if (bgWindow.targetIsVideo && playbackState === MediaPlayer.PlayingState && wallPlayer.hasVideo) {
                        root.errorRetries = 0
                        bgWindow.videoActive = true
                    }
                }

                onHasVideoChanged: {
                    if (bgWindow.targetIsVideo && hasVideo &&
                        (mediaStatus === MediaPlayer.LoadedMedia ||
                         mediaStatus === MediaPlayer.BufferedMedia ||
                         playbackState === MediaPlayer.PlayingState)) {
                        root.errorRetries = 0
                        bgWindow.videoActive = true
                    }
                }

                onErrorOccurred: (error, errorString) => {
                    if (error === MediaPlayer.NoError || !bgWindow.targetIsVideo) return
                    console.warn("Wallpaper video error:", errorString)
                    bgWindow.videoActive = false
                    if (root.errorRetries < root.allWallpapers.length) {
                        root.errorRetries += 1
                        root.setRandom()
                    }
                }
            }

            VideoOutput {
                id: wallVideo
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectCrop
                visible: bgWindow.videoActive || bgWindow.targetIsVideo || opacity > 0
                opacity: bgWindow.videoActive ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }
            }
        }
    }

    // =========================================================
    // 2. INTERACTIVE WALLPAPER SELECTOR OVERLAY
    // =========================================================
    PanelWindow {
        id: pickerWindow

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        visible: root.isOpen || closeAnim.running

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        ParallelAnimation {
            id: openAnim
            NumberAnimation { target: backdrop; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: pickerCard; property: "opacity"; from: 0.0; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: pickerCard; property: "scale"; from: 0.94; to: 1.0; duration: 200; easing.type: Easing.OutBack; easing.overshoot: 1.05 }
            NumberAnimation { target: pickerCard; property: "anchors.verticalCenterOffset"; from: 18; to: 0; duration: 200; easing.type: Easing.OutCubic }
            onFinished: searchInput.forceActiveFocus()
        }

        ParallelAnimation {
            id: closeAnim
            NumberAnimation { target: backdrop; property: "opacity"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: pickerCard; property: "opacity"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: pickerCard; property: "scale"; to: 0.94; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: pickerCard; property: "anchors.verticalCenterOffset"; to: 14; duration: 140; easing.type: Easing.InCubic }
            onFinished: root.isOpen = false
        }

        Rectangle {
            id: backdrop
            anchors.fill: parent
            color: "#66181c24"
            opacity: 0.0

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }

        Rectangle {
            id: pickerCard
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 0
            width: 780
            height: 540
            radius: 20
            color: "#f22e3440"
            border.width: 1
            border.color: "#4c566a"
            opacity: 0.0
            scale: 0.94

            MouseArea {
                anchors.fill: parent
                onClicked: searchInput.forceActiveFocus()
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // --- Top Search & Random Action Bar ---
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        height: 44
                        radius: 12
                        color: "#3b4252"
                        border.width: 1
                        border.color: searchInput.activeFocus ? "#81a1c1" : "#434c5e"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 10

                            Text {
                                text: "󰸉"
                                color: "#88c0d0"
                                font.family: root.appFont
                                font.pixelSize: 17
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Filter wallpapers in ~/.config/walls (Enter to apply, Ctrl+R random)..."
                                    color: "#7b88a1"
                                    font.family: root.appFont
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    width: parent.width
                                    visible: searchInput.text.length === 0
                                }

                                TextInput {
                                    id: searchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: "#eceff4"
                                    selectionColor: "#5e81ac"
                                    selectedTextColor: "#eceff4"
                                    font.family: root.appFont
                                    font.pixelSize: 14
                                    clip: true

                                    onTextChanged: root.filterWallpapers()

                                    Keys.onEscapePressed: root.close()
                                    Keys.onRightPressed: event => {
                                        if (searchInput.cursorPosition === searchInput.text.length) {
                                            root.moveSelection(1)
                                            event.accepted = true
                                        } else {
                                            event.accepted = false
                                        }
                                    }
                                    Keys.onLeftPressed: event => {
                                        if (searchInput.cursorPosition === 0) {
                                            root.moveSelection(-1)
                                            event.accepted = true
                                        } else {
                                            event.accepted = false
                                        }
                                    }
                                    Keys.onDownPressed: event => {
                                        root.moveSelection(3)
                                        event.accepted = true
                                    }
                                    Keys.onUpPressed: event => {
                                        root.moveSelection(-3)
                                        event.accepted = true
                                    }
                                    Keys.onPressed: event => {
                                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_R) {
                                            root.setRandom()
                                            event.accepted = true
                                        }
                                    }
                                    Keys.onReturnPressed: event => {
                                        if (gridView.currentIndex >= 0 && root.filteredWallpapers[gridView.currentIndex]) {
                                            root.setWallpaper(root.filteredWallpapers[gridView.currentIndex])
                                            root.close()
                                        }
                                        event.accepted = true
                                    }
                                }
                            }
                        }
                    }

                    // Random Wallpaper Button
                    Rectangle {
                        height: 44
                        width: randomRow.implicitWidth + 24
                        radius: 12
                        color: randomMouse.containsMouse ? "#4c566a" : "#3b4252"
                        border.width: 1
                        border.color: "#88c0d0"
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Row {
                            id: randomRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: ""
                                color: "#88c0d0"
                                font.family: root.appFont
                                font.pixelSize: 14
                            }
                            Text {
                                text: "Random"
                                color: "#eceff4"
                                font.family: root.appFont
                                font.pixelSize: 13
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: randomMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.setRandom()
                                searchInput.forceActiveFocus()
                            }
                        }
                    }
                }

                // --- Empty Directory Hint ---
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.filteredWallpapers.length === 0

                    Text {
                        anchors.centerIn: parent
                        text: "No wallpapers found in " + root.wallpaperDir
                        color: "#8f9bb3"
                        font.family: root.appFont
                        font.pixelSize: 14
                    }
                }

                // --- 3-Column Thumbnail Grid ---
                GridView {
                    id: gridView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.filteredWallpapers.length > 0
                    clip: true
                    cellWidth: Math.floor(width / 3)
                    cellHeight: 152
                    model: root.filteredWallpapers

                    delegate: Item {
                        id: tileItem
                        width: gridView.cellWidth
                        height: gridView.cellHeight
                        readonly property bool isSelected: index === gridView.currentIndex
                        readonly property bool isActive: modelData === root.currentWallpaper
                        readonly property bool isVid: root.isVideo(modelData)
                        readonly property string thumbPath: isVid ? (root.videoThumbs[modelData] || "") : modelData

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 6
                            radius: 12
                            color: "#3b4252"
                            border.width: tileItem.isSelected ? 2 : (tileItem.isActive ? 1 : 0)
                            border.color: tileItem.isSelected ? "#88c0d0" : "#a3be8c"
                            clip: true

                            // Video placeholder icon while thumbnail generates or if ffmpeg is absent
                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -10
                                visible: tileItem.isVid && tileItem.thumbPath === ""
                                text: "󰕧"
                                color: "#b48ead"
                                font.family: root.appFont
                                font.pixelSize: 28
                            }

                            Image {
                                anchors.fill: parent
                                anchors.margins: tileItem.isSelected ? 2 : 0
                                source: tileItem.thumbPath !== "" ? root.toFileUrl(tileItem.thumbPath) : ""
                                visible: tileItem.thumbPath !== ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: 320
                                sourceSize.height: 180
                                asynchronous: true
                            }

                            // Video badge (top-left)
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.margins: 8
                                width: 22
                                height: 22
                                radius: 11
                                color: "#cc242933"
                                border.width: 1
                                border.color: "#b48ead"
                                visible: tileItem.isVid

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰕧"
                                    color: "#b48ead"
                                    font.family: root.appFont
                                    font.pixelSize: 12
                                }
                            }

                            // Active wallpaper badge (top-right)
                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 8
                                width: 22
                                height: 22
                                radius: 11
                                color: "#e62e3440"
                                border.width: 1
                                border.color: "#a3be8c"
                                visible: tileItem.isActive

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰄬"
                                    color: "#a3be8c"
                                    font.family: root.appFont
                                    font.pixelSize: 13
                                }
                            }

                            // Filename caption bar at bottom of thumbnail
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 26
                                color: "#cc242933"

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    text: modelData.split("/").pop()
                                    color: tileItem.isSelected ? "#88c0d0" : "#eceff4"
                                    font.family: root.appFont
                                    font.pixelSize: 11
                                    font.bold: tileItem.isSelected
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: gridView.currentIndex = index
                                onClicked: {
                                    root.setWallpaper(modelData)
                                    root.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
