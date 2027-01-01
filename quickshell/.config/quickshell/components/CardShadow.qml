import QtQuick
import QtQuick.Effects

Item {
    id: root
    property real blur: 24
    property real offsetX: 0
    property real offsetY: 8
    property real radius: 14
    property real spread: 0
    property color color: "#b8000000"
    property real bleedTop: 0
    property real bleedRight: 0
    property real bleedBottom: 0
    property real bleedLeft: 0

    readonly property real cardW: parent ? parent.width : 0
    readonly property real cardH: parent ? parent.height : 0

    z: -2
    x: -bleedLeft
    y: -bleedTop
    width: cardW + bleedLeft + bleedRight
    height: cardH + bleedTop + bleedBottom
    clip: true

    RectangularShadow {
        x: root.bleedLeft
        y: root.bleedTop
        width: root.cardW
        height: root.cardH
        radius: root.radius
        blur: root.blur
        spread: root.spread
        offset: Qt.vector2d(root.offsetX, root.offsetY)
        color: root.color
    }
}
