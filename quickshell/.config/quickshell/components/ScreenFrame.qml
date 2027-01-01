import QtQuick
import "styles.qml"
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland

// Rounded-corner frame hugging the whole screen, joined seamlessly to the bar.
// Popups attach to this frame (see FrameJoin.qml) so they look like they
// morph out of it.
PanelWindow {
    id: root

    // Keep in sync with popup attachments / FrameJoin usage
    readonly property real frameThickness: 7
    readonly property real screenRadius: 20
    readonly property real innerRadius: 20
    readonly property real barWidth: 48
    readonly property color frameColor: "#2e3440"
    readonly property color cornerColor: frameColor
    readonly property bool sameCornerColor: Qt.colorEqual(cornerColor, frameColor)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: emptyRegion

    Region { id: emptyRegion }

    // Inner ambient shadow cast by the frame/bar onto content behind it
    Item {
        anchors.fill: parent

        Rectangle {
            x: root.barWidth
            y: root.frameThickness
            width: root.width - root.barWidth
            height: 22
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#38000000" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }

        Rectangle {
            x: root.barWidth
            y: root.height - root.frameThickness - 22
            width: root.width - root.barWidth
            height: 22
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 1.0; color: "#38000000" }
            }
        }

        Rectangle {
            x: root.width - root.frameThickness - 22
            y: root.frameThickness
            width: 22
            height: root.height - 2 * root.frameThickness
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 1.0; color: "#38000000" }
            }
        }

        Rectangle {
            x: root.barWidth
            y: root.frameThickness
            width: 26
            height: root.height - 2 * root.frameThickness
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#42000000" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        // Frame band (top / right / bottom) joined to the bar rail
        ShapePath {
            fillColor: root.frameColor
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { path: root.bandPath() }
        }

        // Screen corner cutouts
        ShapePath {
            fillColor: root.cornerColor
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { path: root.cornerPath("tl") }
        }
        ShapePath {
            fillColor: root.sameCornerColor ? "transparent" : root.cornerColor
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { path: root.cornerPath("tr") }
        }
        ShapePath {
            fillColor: root.cornerColor
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { path: root.cornerPath("bl") }
        }
        ShapePath {
            fillColor: root.sameCornerColor ? "transparent" : root.cornerColor
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { path: root.cornerPath("br") }
        }
    }

    function bandPath() {
        const W = width, H = height, t = frameThickness, R = screenRadius, Ri = innerRadius, b = barWidth
        let d = "M " + b + " 0"
        // outer boundary (top -> right -> bottom)
        if (root.sameCornerColor || root.cornerColor.a >= 1) {
            d += " L " + W + " 0"
            d += " L " + W + " " + H
        } else {
            d += " L " + (W - R) + " 0"
            d += " A " + R + " " + R + " 0 0 1 " + W + " " + R
            d += " L " + W + " " + (H - R)
            d += " A " + R + " " + R + " 0 0 1 " + (W - R) + " " + H
        }
        d += " L " + b + " " + H
        // inner boundary (rounded corners on all four sides, left side merges with bar)
        d += " L " + b + " " + (H - t - Ri)
        d += " A " + Ri + " " + Ri + " 0 0 0 " + (b + Ri) + " " + (H - t)
        d += " L " + (W - t - Ri) + " " + (H - t)
        d += " A " + Ri + " " + Ri + " 0 0 0 " + (W - t) + " " + (H - t - Ri)
        d += " L " + (W - t) + " " + (t + Ri)
        d += " A " + Ri + " " + Ri + " 0 0 0 " + (W - t - Ri) + " " + t
        d += " L " + (b + Ri) + " " + t
        d += " A " + Ri + " " + Ri + " 0 0 0 " + b + " " + (t + Ri)
        d += " Z"
        return d
    }

    function cornerPath(which) {
        const W = width, H = height, R = screenRadius
        if (which === "tl")
            return "M 0 0 L " + R + " 0 A " + R + " " + R + " 0 0 0 0 " + R + " Z"
        if (which === "tr")
            return "M " + W + " 0 L " + (W - R) + " 0 A " + R + " " + R + " 0 0 1 " + W + " " + R + " Z"
        if (which === "bl")
            return "M 0 " + H + " L " + R + " " + H + " A " + R + " " + R + " 0 0 1 0 " + (H - R) + " Z"
        return "M " + W + " " + H + " L " + (W - R) + " " + H + " A " + R + " " + R + " 0 0 0 " + W + " " + (H - R) + " Z"
    }
}
