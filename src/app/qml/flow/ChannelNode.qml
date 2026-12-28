import QtQuick
import FluxFtp

// A shore of the channel: a tile with an icon. pulse(): a ring runs out from it when files arrive.
Item {
    id: node

    property string iconPath
    property color tint: Theme.textDim
    property bool lit: false
    property real side: 28

    implicitWidth: side
    implicitHeight: side

    function pulse(color) {
        if (Theme.reducedMotion)
            return
        ring.border.color = color
        wave.restart()
        hop.restart()
    }

    Rectangle {
        id: ring
        anchors.centerIn: parent
        width: node.side
        height: node.side
        radius: node.side * 0.28
        color: "transparent"
        border.width: 1.5
        opacity: 0
    }
    ParallelAnimation {
        id: wave
        NumberAnimation { target: ring; property: "scale"; from: 1; to: 1.7; duration: 620; easing.type: Easing.OutCubic }
        NumberAnimation { target: ring; property: "opacity"; from: 0.8; to: 0; duration: 620; easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: hop
        NumberAnimation { target: tile; property: "scale"; to: 1.1; duration: 110; easing.type: Easing.OutCubic }
        NumberAnimation { target: tile; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack }
    }

    Rectangle {
        id: tile
        anchors.fill: parent
        radius: node.side * 0.28
        color: Theme.background
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.alpha(node.lit ? node.tint : Theme.textDim, node.lit ? 0.14 : 0.08)
            border.width: 1
            border.color: Theme.alpha(node.lit ? node.tint : Theme.textDim, node.lit ? 0.32 : 0.2)
            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durMed } }
            Behavior on border.color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durMed } }
        }
        Icon {
            anchors.centerIn: parent
            path: node.iconPath
            size: node.side * 0.5
            strokeWidth: 1.75
            color: node.lit ? node.tint : Theme.textDim
            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durMed } }
        }
    }
}
