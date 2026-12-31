import QtQuick
import QtQuick.Shapes

// Draws a rounded card + both concave wall fillets + a full-width wall seal
// as ONE ShapePath so translucent fills never show seams or dark overlap arcs.
Shape {
    id: root

    property string side: "top"       // "top" | "bottom" | "left" | "right"
    property real radius: 14          // card corner radius
    property real fillet: 14          // concave fillet radius (0 = flat flush join)
    property real wallOverlap: 3      // px extended into the wall across the full seam
    property color color: "#f22e3440" // single fill color for card + fillets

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
        PathSvg { path: root.buildPath() }
    }

    function buildPath() {
        if (cardW <= 0 || cardH <= 0) return ""

        const isVert = (side === "left" || side === "right")
        const W = isVert ? cardH : cardW
        const H = isVert ? cardW : cardH
        const w = Math.max(0, wallOverlap)
        const r = Math.max(0, Math.min(radius, W / 2, H / 2))
        const f = Math.max(0, Math.min(fillet, H - r))

        let map
        let flip = false
        if (side === "top") {
            map = (x, y) => [x, y]
            flip = false
        } else if (side === "bottom") {
            map = (x, y) => [x, cardH - y]
            flip = true
        } else if (side === "left") {
            map = (x, y) => [y, x]
            flip = true
        } else {
            map = (x, y) => [cardW - y, x]
            flip = false
        }

        const P = (x, y) => {
            const p = map(x, y)
            return (p[0] + pad) + " " + (p[1] + pad)
        }
        const S = sw => flip ? (1 - sw) : sw

        let d = ""

        if (f <= 0) {
            d = "M " + P(0, -w) + " L " + P(0, H - r)
            if (r > 0) d += " A " + r + " " + r + " 0 0 " + S(0) + " " + P(r, H)
            d += " L " + P(W - r, H)
            if (r > 0) d += " A " + r + " " + r + " 0 0 " + S(0) + " " + P(W, H - r)
            d += " L " + P(W, -w) + " Z"
            return d
        }

        let fcx = -f
        let tx = 0
        let ty = f
        const hasCornerArc = (f < r)

        if (hasCornerArc) {
            // S-curve: fillet flares smoothly off the card's rounded wall-side corner
            fcx = r - 2 * Math.sqrt(r * f)
            const dist = r + f
            tx = fcx + f * (r - fcx) / dist
            ty = f + f * (r - f) / dist
        }

        d = "M " + P(fcx, -w) + " L " + P(fcx, 0)
        d += " A " + f + " " + f + " 0 0 " + S(1) + " " + P(tx, ty)

        if (hasCornerArc) {
            d += " A " + r + " " + r + " 0 0 " + S(0) + " " + P(0, r)
        }

        d += " L " + P(0, H - r)
        if (r > 0) d += " A " + r + " " + r + " 0 0 " + S(0) + " " + P(r, H)
        d += " L " + P(W - r, H)
        if (r > 0) d += " A " + r + " " + r + " 0 0 " + S(0) + " " + P(W, H - r)
        d += " L " + P(W, hasCornerArc ? r : f)

        if (hasCornerArc) {
            d += " A " + r + " " + r + " 0 0 " + S(0) + " " + P(W - tx, ty)
        }

        d += " A " + f + " " + f + " 0 0 " + S(1) + " " + P(W - fcx, 0)
        d += " L " + P(W - fcx, -w) + " Z"
        return d
    }
}
