import QtQuick
import QtQuick.Controls.Basic
import FluxFtp

// The folders above a file list. A click opens a folder in the pane, the chevron unfolds it.
Item {
    id: root

    required property FilePane pane
    required property FolderTree tree
    required property string side
    required property DragLayer dnd
    readonly property int rowHeight: 26
    readonly property int dropRow: dnd.active && dnd.target && dnd.target.side === side ? dnd.target.node : -1

    signal menuRequested(point at, string path)

    function rowAt(y) {
        const p = y + list.contentY - list.originY - list.topMargin
        const r = Math.floor(p / rowHeight)
        return p >= 0 && r < list.count ? r : -1
    }
    function reveal() {
        if (tree && tree.currentRow >= 0)
            list.positionViewAtIndex(tree.currentRow, ListView.Contain)
    }
    Connections {
        target: root.tree
        function onCurrentRowChanged() { Qt.callLater(root.reveal) }
    }
    onTreeChanged: Qt.callLater(reveal)

    ListView {
        id: list
        objectName: root.side + "Tree"
        anchors.fill: parent
        topMargin: 4
        bottomMargin: 4
        model: root.tree
        clip: true
        interactive: false
        SmoothWheel { step: 104 }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 10 }
        add: Transition { enabled: !Theme.reducedMotion; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.durFast } }
        displaced: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "y"; duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
            NumberAnimation { property: "opacity"; to: 1; duration: Theme.durFast }
        }

        delegate: Item {
            id: node
            required property int index
            required property string name
            required property string path
            required property int depth
            required property bool expanded
            required property bool leaf
            readonly property bool current: root.tree && root.tree.currentRow === index
            readonly property bool isDrop: root.dropRow === index
            width: ListView.view.width
            height: root.rowHeight
            Accessible.role: Accessible.TreeItem
            Accessible.name: name
            Accessible.selected: current

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                radius: Theme.radiusSmall
                color: node.isDrop ? Theme.alpha(Theme.info, 0.2) : node.current ? Theme.muted : hover.hovered && !root.dnd.active ? Theme.alpha(Theme.muted, 0.5) : Theme.alpha(Theme.muted, 0)
                Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: 90 } }
            }
            HoverHandler { id: hover }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: e => {
                    if (e.button === Qt.RightButton)
                        root.menuRequested(mapToItem(root, e.x, e.y), node.path)
                    else if (root.pane.path !== node.path)
                        root.pane.open(node.path)
                }
                onDoubleClicked: e => { if (e.button === Qt.LeftButton) root.tree.toggle(node.index) }
            }
            Row {
                x: 10 + node.depth * 14
                height: parent.height
                spacing: 4
                Item {
                    width: 18
                    height: parent.height
                    Icon {
                        anchors.centerIn: parent
                        visible: !node.leaf
                        path: Icons.chevronRight
                        size: 11
                        strokeWidth: 2.4
                        color: arrow.containsMouse ? Theme.text : Theme.textFaint
                        rotation: node.expanded ? 90 : 0
                        Behavior on rotation { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic } }
                    }
                    MouseArea { id: arrow; anchors.fill: parent; hoverEnabled: true; enabled: !node.leaf; onClicked: root.tree.toggle(node.index) }
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    path: node.depth === 0 ? (root.side === "local" ? Icons.drive : Icons.server) : node.current || node.isDrop ? Icons.folderOpen : Icons.folder
                    size: 14
                    strokeWidth: 1.8
                    color: node.depth === 0 ? Theme.textDim : Theme.warn
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 3
                    width: Math.max(0, Math.min(implicitWidth, node.width - x - parent.x - 12))
                    text: node.name
                    color: node.current ? Theme.text : Theme.textDim
                    elide: Text.ElideRight
                }
            }
        }
    }
}
