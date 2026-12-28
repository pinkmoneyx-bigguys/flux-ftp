import QtQuick
import QtQuick.Controls.Basic
import FluxFtp

// The talk with the servers: commands and answers
Item {
    id: root

    property bool pinned: true
    // a command of one's own is for FTP: SFTP has none
    readonly property bool canCommand: Session.ready && Session.current.site.protocol !== "sftp"
    function send() {
        const line = command.text.trim()
        if (!line)
            return
        root.pinned = true
        command.field.selectAll()
        Core.call("remote_command", { tab: Session.current.number, path: line }, (r, err) => {
            if (!err)
                return
            lines.append({ dir: "error", line: err.message })
            Qt.callLater(list.positionViewAtEnd)
        })
    }
    function clear() { lines.clear() }
    function copyAll() {
        const out = []
        for (let i = 0; i < lines.count; ++i) {
            const l = lines.get(i)
            out.push(({ out: "> ", in: "< ", error: "! " }[l.dir] ?? "  ") + l.line)
        }
        Desktop.copyText(out.join("\n"))
    }
    readonly property int count: lines.count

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
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: command.visible ? command.top : parent.bottom }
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
                path: entry.dir === "error" ? Icons.alert : entry.dir === "out" ? Icons.forward : entry.dir === "in" ? Icons.back : Icons.info
                size: 11
                strokeWidth: 2.2
                color: entry.dir === "error" ? Theme.error : entry.dir === "out" ? Theme.upload : entry.dir === "in" ? Theme.download : Theme.textFaint
            }
            TextEdit {
                id: text
                x: Theme.sp(4) + 22
                y: 2
                width: parent.width - x - Theme.sp(4)
                textFormat: TextEdit.PlainText
                text: entry.line
                readOnly: true
                selectByMouse: true
                selectionColor: Theme.selection
                selectedTextColor: Theme.text
                color: entry.dir === "error" || /^[45]\d\d/.test(entry.line) && entry.dir !== "out" ? Theme.error : entry.dir === "out" ? Theme.text : Theme.textDim
                font.family: Theme.fontMono
                font.pixelSize: 12
                wrapMode: TextEdit.Wrap
            }
        }
    }
    UiInput {
        id: command
        objectName: "logCommand"
        visible: root.canCommand
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.sp(3); topMargin: Theme.sp(1) }
        iconPath: Icons.terminal
        placeholderText: qsTr("Command for the server, for example SITE HELP")
        field.font.family: text ? Theme.fontMono : Theme.font
        onAccepted: root.send()
    }
    Label {
        anchors.centerIn: list
        visible: lines.count === 0
        text: qsTr("What the servers say will appear here")
        color: Theme.textFaint
    }
}
