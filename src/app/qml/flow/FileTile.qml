import QtQuick
import FluxFtp

// Плитка вида файла, как в таблицах Flux
Rectangle {
    id: tile

    property string category: "file"
    property real side: 24
    property bool open: false // папка приоткрывается, когда над ней держат файлы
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
