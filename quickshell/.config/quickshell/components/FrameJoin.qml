import QtQuick
import "styles.qml"
import QtQuick.Shapes

// Concave "morph" piece that joins a card to a frame wall with a liquid fillet.
// Place as a child of the card it belongs to. Use solid #2e3440 on both the card
// and ScreenFrame/Bar so seamOverlap and bridgeWall leave zero visible lines.
Shape {
    id: root

    property string side: "top"        // "top" | "bottom" | "left" | "right"
    property string corner: "top-left" // "top-left" | "top-right" | "bottom-left" | "bottom-right"
    property real radius: 14           // card corner radius
    property real fillet: 14           // concave fillet radius
    property real seamOverlap: 1.5     // px tucked behind the card to kill AA arc seams
    property real wallOverlap: 3       // px extended into the wall/bar to kill the straight seam
    property bool bridgeWall: true     // extends the wall seal to the card midpoint
    property color color: "#2e3440"    // match card and ScreenFrame/Bar solid color

    readonly property real cardW: parent ? parent.width : 0
    readonly property real cardH: parent ? parent.height : 0
    readonly property real pad: Math.max(80, Math.ceil(Math.max(fillet, wallOverlap) + 16))

    x: -pad
    y: -pad
    z: -1
    width: cardW + 2 * pad
    height: cardH + 2 * pad
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: root.color
        strokeColor: "transparent"
        strokeWidth: 0
        PathSvg { path: root.shapePath() }
    }

    function shapePath() {
        if (cardW <= 0 || cardH <= 0) return ""

        const r = Math.max(1, radius)
        const f = Math.max(0, fillet)
        const w = Math.max(0, wallOverlap)
        const e = Math.max(0, Math.min(seamOverlap, r - 0.5))
        const isVert = (side === "left" || side === "right")
        const span = isVert ? cardH : cardW
        const endX = bridgeWall ? Math.max(r, span / 2 + 1) : r

        let map
        let sw = 1
        if (side === "top" && corner === "top-left") {
            map = (x, y) => [x, y]; sw = 1
        } else if (side === "top" && corner === "top-right") {
            map = (x, y) => [cardW - x, y]; sw = 0
        } else if (side === "bottom" && corner === "bottom-left") {
            map = (x, y) => [x, cardH - y]; sw = 0
        } else if (side === "bottom" && corner === "bottom-right") {
            map = (x, y) => [cardW - x, cardH - y]; sw = 1
        } else if (side === "left" && corner === "top-left") {
            map = (x, y) => [y, x]; sw = 0
        } else if (side === "left" && corner === "bottom-left") {
            map = (x, y) => [y, cardH - x]; sw = 1
        } else if (side === "right" && corner === "top-right") {
            map = (x, y) => [cardW - y, x]; sw = 1
        } else {
            map = (x, y) => [cardW - y, cardH - x]; sw = 0
        }

        const P = (x, y) => {
            const p = map(x, y)
            return (p[0] + pad) + " " + (p[1] + pad)
        }

        if (f <= 0) {
            return "M " + P(0, -w) + " L " + P(0, e) + " L " + P(endX, e) + " L " + P(endX, -w) + " Z"
        }

        // Natural geometry: wall on top (y <= 0), card corner at origin, fillet to the left.
        const fcx = r - 2 * Math.sqrt(r * f)
        const cx = r, cy = r
        const fx = fcx, fy = f
        const dist = r + f
        const tx = fx + f * (cx - fx) / dist
        const ty = fy + f * (cy - fy) / dist

        // Shift the inner arc strictly behind the card corner along the tangent normal.
        const nx = (cx - tx) / r
        const ny = (cy - ty) / r
        const itx = tx + e * nx
        const ity = ty + e * ny
        const ir = r - e

        let d = "M " + P(fcx, -w) + " L " + P(fcx, 0)
        d += " A " + f + " " + f + " 0 0 " + sw + " " + P(tx, ty)
        d += " L " + P(itx, ity)
        d += " A " + ir + " " + ir + " 0 0 " + sw + " " + P(r, e)
        d += " L " + P(endX, e)
        d += " L " + P(endX, -w) + " Z"
        return d
    }
}
