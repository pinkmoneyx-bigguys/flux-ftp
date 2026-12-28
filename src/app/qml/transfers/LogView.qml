import QtQuick
import QtQuick.Controls.Basic
import FluxFtp

// Разговор с сервером: команды и ответы
Item {
    id: root

    property bool pinned: true
    function clear() { lines.clear() }

    ListModel { id: lines }
    Connections {
        target: Core
        function onLog(batch) {
            for (const l of batch)
                lines.append({ dir: l.dir, line: l.text })
            if (lines.count > 1500)
                lines.remove(0, lines.count - 1200)
            if (root.pinned)
                Qt.callLater(list.positionViewAtEnd)
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        topMargin: 8
        bottomMargin: 8
        model: lines
        clip: true
        interactive: false
        onContentYChanged: root.pinned = contentY >= originY + contentHeight + bottomMargin - height - 24
        onHeightChanged: if (root.pinned) Qt.callLater(positionViewAtEnd)
        SmoothWheel { step: 100 }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 10 }
        delegate: Item {
            id: entry
            required property string dir
            required property string line
            width: ListView.view.width
            height: text.implicitHeight + 4
            Icon {
                x: Theme.sp(4)
                y: 5
                path: entry.dir === "out" ? Icons.forward : entry.dir === "in" ? Icons.back : Icons.info
                size: 11
                strokeWidth: 2.2
                color: entry.dir === "out" ? Theme.upload : entry.dir === "in" ? Theme.download : Theme.textFaint
            }
            TextEdit {
                id: text
                x: Theme.sp(4) + 22
                y: 2
                width: parent.width - x - Theme.sp(4)
                text: entry.line
                readOnly: true
                selectByMouse: true
                selectionColor: Theme.selection
                selectedTextColor: Theme.text
                color: /^[45]\d\d/.test(entry.line) && entry.dir === "in" ? Theme.error : entry.dir === "out" ? Theme.text : Theme.textDim
                font.family: Theme.fontMono
                font.pixelSize: 12
                wrapMode: TextEdit.Wrap
            }
        }
    }
    Text {
        anchors.centerIn: parent
        visible: lines.count === 0
        text: "Здесь появится разговор с сервером"
        color: Theme.textFaint
        font.family: Theme.fontText
        font.pixelSize: Theme.textSm
    }
}
