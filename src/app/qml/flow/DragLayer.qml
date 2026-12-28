import QtQuick
import FluxFtp

// Dragging between the panes: a stack of tiles under the pointer leans into the movement, and the pane
// below shows where the files will land.
Item {
    id: layer

    property bool active: false
    property string from
    property var items: []
    property point pointer
    // {side, path, row, node}: the pane under the pointer, the folder that takes the files, and its row in the
    // list or in the tree (-1: the open folder itself); null: they cannot be dropped here
    property var target: null
    // finds the target under a point of the scene; set by Main
    property var probe: () => null

    signal dropped(var items, string from, var target)

    function begin(side, list, at) {
        from = side
        items = list
        pointer = at
        card.settle(at)
        active = true
        drag(at)
    }
    function drag(at) {
        pointer = at
        target = probe(at, from)
    }
    function finish() {
        if (!active)
            return
        active = false
        const t = target
        target = null
        if (t)
            dropped(items, from, t)
    }
    function cancel() {
        active = false
        target = null
    }

    Item {
        id: card
        property real lean: 0
        property real _px: 0
        property real _py: 0
        x: _px + 14
        y: _py + 10
        visible: opacity > 0.01
        opacity: layer.active ? 1 : 0
        scale: layer.active ? 1 : 0.92
        rotation: lean
        transformOrigin: Item.TopLeft
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: 120 } }
        Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        function settle(p) {
            _px = p.x
            _py = p.y
            lean = 0
        }
        FrameAnimation {
            running: layer.active
            onTriggered: {
                if (Theme.reducedMotion) {
                    card.settle(layer.pointer)
                    return
                }
                const k = 1 - Math.exp(-Math.min(frameTime, 0.05) * 30)
                const dx = layer.pointer.x - card._px
                card._px += dx * k
                card._py += (layer.pointer.y - card._py) * k
                card.lean += (Math.max(-9, Math.min(9, dx * 0.32)) - card.lean) * (1 - Math.exp(-Math.min(frameTime, 0.05) * 14))
            }
        }

        // the edges of the next ones show below the first
        Repeater {
            model: Math.min(3, layer.items.length)
            Rectangle {
                required property int index
                z: -index
                x: index * 5
                y: index * 5
                width: 210 - index * 10
                height: 38
                radius: Theme.radiusCtl
                color: Theme.popover
                border.width: 1
                border.color: Theme.alpha(Theme.text, 0.16)
                opacity: 1 - index * 0.25
            }
        }
        FileTile {
            x: 7
            y: 7
            category: layer.items.length > 0 ? layer.items[0].category : "file"
        }
        Label {
            x: 40
            y: 0
            width: layer.items.length > 1 ? 130 : 160
            height: 38
            text: layer.items.length > 0 ? layer.items[0].name : ""
            elide: Text.ElideMiddle
            verticalAlignment: Text.AlignVCenter
        }
        Rectangle {
            visible: layer.items.length > 1
            x: 210 - width - 9
            y: 9
            width: Math.max(20, countText.implicitWidth + 10)
            height: 20
            radius: 10
            color: Theme.primary
            Text {
                id: countText
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: layer.items.length
                color: Theme.primaryText
                font.family: Theme.fontText
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }
}
