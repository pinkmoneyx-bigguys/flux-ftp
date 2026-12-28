import QtQuick
import FluxFtp

// Tiles that fly between the rows and the channel. A layer over the window that lets the mouse through.
Item {
    id: layer

    // from, to: points of the scene; category: kind of the file; list: the view it lands in, followed as it scrolls
    function fly(from, to, category, delay, list) {
        if (Theme.reducedMotion)
            return
        flight.createObject(layer, { from, to, category, delay, list: list ?? null, scrolled: list?.contentY ?? 0 })
    }

    Component {
        id: flight
        Item {
            id: f
            property point from
            property point to
            property string category
            property int delay
            property Flickable list
            property real scrolled: 0
            readonly property bool landing: list !== null
            readonly property real goal: to.y - (list ? list.contentY - scrolled : 0)
            property real t: 0
            // an arc: sideways first, then down (the other way round when landing)
            readonly property point bend: landing ? Qt.point(to.x, from.y - 34) : Qt.point(from.x + (to.x - from.x) * 0.25, Math.min(from.y, to.y) - 26)
            readonly property real u: 1 - t

            x: u * u * from.x + 2 * u * t * bend.x + t * t * to.x
            y: u * u * from.y + 2 * u * t * bend.y + t * t * goal
            opacity: 0
            scale: landing ? 0.7 + 0.3 * t : 1 - 0.3 * t

            FileTile {
                anchors.centerIn: parent
                category: f.category
                side: 26
                Rectangle {
                    z: -1
                    anchors.fill: parent
                    radius: parent.radius
                    color: Theme.background
                }
            }
            SequentialAnimation {
                running: true
                PauseAnimation { duration: f.delay }
                ParallelAnimation {
                    NumberAnimation { target: f; property: "t"; to: 1; duration: 520; easing.type: Theme.glide.type; easing.bezierCurve: Theme.glide.bezierCurve }
                    SequentialAnimation {
                        NumberAnimation { target: f; property: "opacity"; to: 1; duration: 90 }
                        PauseAnimation { duration: 320 }
                        NumberAnimation { target: f; property: "opacity"; to: 0; duration: 110 }
                    }
                }
                ScriptAction { script: f.destroy() }
            }
        }
    }
}
