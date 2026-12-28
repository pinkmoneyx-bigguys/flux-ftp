import QtQuick
import FluxFtp

// The tile of a file kind, as in the tables of Flux
Rectangle {
    id: tile

    property string category: "file"
    property real side: 24
    property bool open: false // a folder opens a little while files are held over it
    readonly property color tint: Format.kindColor(category)
    readonly property bool quiet: tint === Theme.textDim

    implicitWidth: side
    implicitHeight: side
    radius: side * 0.25
    color: Theme.alpha(tint, quiet ? 0.06 : 0.12)
    border.width: 1
    border.color: Theme.alpha(tint, 0.18)

    Icon {
        anchors.centerIn: parent
        path: tile.open && tile.category === "dir" ? Icons.folderOpen : Format.kindIcon(tile.category)
        size: Math.round(tile.side * 0.54)
        strokeWidth: 1.9
        color: tile.tint
    }
}
