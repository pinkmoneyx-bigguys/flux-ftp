import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Batches of the queue in rows, like the table of Flux Torrent. A row unfolds into its files.
Item {
    id: root

    property string show: "all"
    readonly property int count: list.count
    function act(command, batch, more) { Core.call(command, Object.assign({ id: batch.id }, more ?? {})) }

    ListView {
        id: list
        objectName: "transferList"
        anchors.fill: parent
        model: TransferFilter { source: Transfers; show: root.show }
        clip: true
        interactive: false
        SmoothWheel { step: 108 }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 10 }
        add: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.durMed }
            NumberAnimation { property: "x"; from: -16; to: 0; duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
        }
        remove: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "opacity"; to: 0; duration: Theme.durFast }
            NumberAnimation { property: "x"; to: 24; duration: Theme.durFast }
        }
        displaced: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "y"; duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
            NumberAnimation { property: "opacity"; to: 1; duration: Theme.durFast }
            NumberAnimation { property: "x"; to: 0; duration: Theme.durFast }
        }

        delegate: Rectangle {
            id: row
            required property var batch
            required property int index
            readonly property bool up: batch.direction === "upload"
            readonly property bool active: !batch.settled
            readonly property bool still: batch.state === "paused" || batch.state === "asking"
            readonly property color tint: batch.state === "failed" ? Theme.error : still ? Theme.warn : up ? Theme.upload : Theme.download
            readonly property real part: batch.state === "done" ? 1
                                       : batch.state === "failed" ? batch.filesDone / Math.max(1, batch.filesDone + batch.errorCount)
                                       : batch.bytesTotal > 0 ? Math.min(1, batch.bytesDone / batch.bytesTotal)
                                       : batch.filesTotal > 0 ? batch.filesDone / batch.filesTotal : 0
            readonly property var files: batch.files ?? []
            readonly property string title: batch.count > 1 ? qsTr("%1 and %n more", "", batch.count - 1).arg(batch.name) : batch.name
            readonly property string stateText: {
                const b = batch
                const some = b.filesTotal > 1 ? qsTr("%1 of %2", "files done of all").arg(b.filesDone).arg(Format.files(b.filesTotal)) : ""
                switch (b.state) {
                case "scanning": return qsTr("Counting files: %1").arg(b.filesTotal)
                case "running": return some !== "" ? some + (b.current ? "  " + b.current : "") : up ? qsTr("Uploading") : qsTr("Downloading")
                case "paused": return b.note || (some !== "" ? qsTr("Paused: %1").arg(some) : qsTr("Paused"))
                case "asking": return qsTr("Waiting for your decision: %1").arg(Format.files(b.question ? b.question.count : 1))
                case "waiting": return qsTr("In the queue")
                case "done": {
                    const done = b.filesDone > 0 || b.skipped === 0 ? (up ? qsTr("Uploaded: %1") : qsTr("Downloaded: %1")).arg(Format.files(b.filesDone)) : ""
                    const same = b.skipped > 0 ? qsTr("skipped: %1").arg(b.skipped) : ""
                    return [done, same].filter(t => t !== "").join(", ")
                }
                default: return b.errorCount === 1 ? b.error : b.errorCount > 0 ? qsTr("Not transferred: %1").arg(Format.files(b.errorCount)) + (b.error ? ". " + b.error : "") : b.note
                }
            }
            readonly property bool narrow: width < 860
            readonly property bool tiny: width < 740
            readonly property real filesHeight: batch.open ? Math.min(files.length, 7) * 26 + (batch.hidden > 0 ? 24 : 0) + 8 : 0

            width: ListView.view.width
            height: 54 + filesHeight
            clip: heightMove.running
            Behavior on height { enabled: !Theme.reducedMotion; NumberAnimation { id: heightMove; duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
            color: hover.hovered ? Theme.alpha(Theme.muted, 0.35) : Theme.alpha(Theme.muted, 0)
            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
            HoverHandler { id: hover }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: menu.popup() }
            TapHandler { onDoubleTapped: root.act("batch_show", row.batch, { on: !row.batch.open }) }

            RowLayout {
                width: parent.width
                height: 53
                anchors.leftMargin: 0
                spacing: 12

                ToolIcon {
                    Layout.leftMargin: Theme.sp(2)
                    Layout.rightMargin: -8
                    objectName: "unfold"
                    implicitWidth: 24
                    implicitHeight: 24
                    iconSize: 12
                    text: row.batch.open ? qsTr("Hide the files") : qsTr("Show the files")
                    placement: "top"
                    iconPath: Icons.chevronRight
                    rotation: row.batch.open ? 90 : 0
                    Behavior on rotation { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic } }
                    onClicked: root.act("batch_show", row.batch, { on: !row.batch.open })
                }
                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 9
                    color: Theme.alpha(row.tint, 0.14)
                    border.width: 1
                    border.color: Theme.alpha(row.tint, 0.24)
                    Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durMed } }
                    // the arrow turns into a tick when everything has arrived
                    Repeater {
                        model: 5
                        Icon {
                            required property int index
                            readonly property bool on: index === (row.batch.state === "done" ? 1 : row.batch.state === "failed" ? 2 : row.batch.state === "paused" ? 3 : row.batch.state === "asking" ? 4 : 0)
                            anchors.centerIn: parent
                            path: [row.up ? Icons.forward : Icons.back, Icons.check, Icons.alert, Icons.pause, Icons.merge][index]
                            size: 16
                            strokeWidth: 1.9
                            color: row.tint
                            opacity: on ? 1 : 0
                            scale: on ? 1 : 0.6
                            Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
                            Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Easing.OutBack } }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 120
                    spacing: 3
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Label { Layout.maximumWidth: row.width * 0.3; text: row.title; font.weight: Font.Medium; elide: Text.ElideMiddle }
                        Label {
                            Layout.fillWidth: true
                            text: row.up ? row.batch.siteName + ":" + row.batch.dest : row.batch.siteName + " → " + row.batch.dest
                            color: Theme.textFaint
                            font.pixelSize: Theme.textXs
                            elide: Text.ElideMiddle
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: row.stateText
                        color: row.batch.state === "failed" || row.still ? row.tint : Theme.textDim
                        font.pixelSize: Theme.textXs
                        elide: Text.ElideRight
                    }
                }
                Label {
                    visible: !row.narrow
                    Layout.preferredWidth: 140
                    text: row.active && row.batch.bytesDone > 0 ? qsTr("%1 of %2", "bytes done of all").arg(Format.size(row.batch.bytesDone)).arg(Format.size(row.batch.bytesTotal)) : Format.size(row.batch.bytesTotal)
                    color: Theme.textDim
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                UiProgress {
                    Layout.preferredWidth: row.tiny ? 90 : 150
                    Layout.leftMargin: 6
                    value: row.part
                    color: row.tint
                    active: row.active && !row.still
                }
                Label {
                    Layout.preferredWidth: 36
                    text: Math.floor(row.part * 100) + "%"
                    color: Theme.textDim
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                RollingText {
                    Layout.preferredWidth: 84
                    identity: row.batch.id
                    value: row.batch.speed
                    text: row.active ? Format.speed(row.batch.speed) : "—"
                    color: row.active && row.batch.speed > 0 ? row.tint : Theme.textFaint
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                Label {
                    visible: !row.tiny
                    Layout.preferredWidth: 72
                    text: row.active ? Format.eta(row.batch.eta) : "—"
                    color: row.active ? Theme.text : Theme.textFaint
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                RowLayout {
                    Layout.fillWidth: false
                    Layout.minimumWidth: 92
                    Layout.rightMargin: Theme.sp(3)
                    spacing: 2
                    Item { Layout.fillWidth: true }
                    UiButton { objectName: "decide"; visible: row.batch.state === "asking" || row.batch.question; implicitHeight: 28; focusPolicy: Qt.NoFocus; text: qsTr("Decide"); onClicked: Transfers.decide(row.batch.id) }
                    ToolIcon { objectName: "retryBatch"; visible: row.batch.canRetry; placement: "top"; text: qsTr("Try again"); iconPath: Icons.refresh; onClicked: root.act("batch_retry", row.batch) }
                    ToolIcon {
                        objectName: "pauseBatch"
                        readonly property bool go: row.batch.state === "paused"
                        visible: row.active && row.batch.state !== "asking"
                        placement: "top"
                        text: go ? qsTr("Continue") : qsTr("Pause")
                        iconPath: go ? Icons.play : Icons.pause
                        onClicked: {
                            if (go && Transfers.paused)
                                Core.call("queue_pause", { id: 0, on: false })
                            root.act(go ? "batch_resume" : "batch_pause", row.batch)
                        }
                    }
                    ToolIcon { objectName: "removeBatch"; placement: "top"; text: row.active ? qsTr("Stop and remove") : qsTr("Remove from the list"); iconPath: Icons.x; onClicked: root.act("batch_remove", row.batch) }
                }
            }

            // --- Files ---------------------------------------------------------------------------
            Loader {
                y: 53
                width: parent.width
                height: row.filesHeight
                active: row.batch.open || heightMove.running
                sourceComponent: Item {
                    ListView {
                        id: files
                        objectName: "batchFiles"
                        width: parent.width
                        height: Math.min(row.files.length, 7) * 26
                        // a number, not the list itself: the rows stay while their contents change ten times a second
                        model: row.files.length
                        clip: true
                        interactive: false
                        SmoothWheel { step: 78 }
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 10 }
                        delegate: Item {
                            id: line
                            required property int index
                            readonly property var file: row.files[index] ?? ({ stage: "", name: "" })
                            readonly property real part: file.stage === "done" ? 1 : file.size > 0 ? Math.min(1, file.done / file.size) : 0
                            width: ListView.view.width
                            height: 26
                            HoverHandler { id: over }
                            Rectangle { anchors.fill: parent; anchors.leftMargin: 40; anchors.rightMargin: 12; radius: Theme.radiusSmall; color: Theme.alpha(Theme.muted, over.hovered ? 0.6 : 0) }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 52
                                anchors.rightMargin: 16
                                spacing: 10
                                Icon {
                                    path: ({ running: row.up ? Icons.forward : Icons.back, failed: Icons.alert, asking: Icons.merge, done: Icons.check, skipped: Icons.minus })[line.file.stage] ?? Icons.clock
                                    size: 12
                                    strokeWidth: 2
                                    color: line.file.stage === "failed" ? Theme.error : line.file.stage === "asking" ? Theme.warn : line.file.stage === "running" || line.file.stage === "done" ? row.tint : Theme.textFaint
                                }
                                Label { Layout.fillWidth: true; Layout.preferredWidth: 3; text: line.file.name; color: line.file.stage === "skipped" ? Theme.textFaint : Theme.textDim; font.pixelSize: Theme.textXs; elide: Text.ElideMiddle }
                                Label {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 2
                                    text: line.file.error || (({ skipped: qsTr("Skipped"), asking: qsTr("Needs your decision") })[line.file.stage] ?? "")
                                    color: line.file.stage === "failed" ? Theme.error : Theme.textFaint
                                    font.pixelSize: Theme.textXs
                                    elide: Text.ElideRight
                                }
                                Label { text: line.file.stage === "running" ? Math.floor(line.part * 100) + "%" : ""; color: row.tint; font.family: Theme.fontMono; font.pixelSize: 11 }
                                Label { Layout.preferredWidth: 70; text: Format.size(line.file.size); color: Theme.textFaint; font.family: Theme.fontMono; font.pixelSize: 11; horizontalAlignment: Text.AlignRight }
                                Row {
                                    Layout.preferredWidth: 50
                                    spacing: 2
                                    layoutDirection: Qt.RightToLeft
                                    ToolIcon { implicitWidth: 24; implicitHeight: 24; iconSize: 11; visible: over.hovered && (line.file.stage === "waiting" || line.file.stage === "failed" || line.file.stage === "running"); placement: "top"; text: qsTr("Remove this file"); iconPath: Icons.x; onClicked: root.act("batch_remove", row.batch, { file: line.file.id }) }
                                    ToolIcon { implicitWidth: 24; implicitHeight: 24; iconSize: 12; visible: over.hovered && line.file.stage === "failed" && !line.file.scan; placement: "top"; text: qsTr("Try again"); iconPath: Icons.refresh; onClicked: root.act("batch_retry", row.batch, { file: line.file.id }) }
                                }
                            }
                        }
                    }
                    Label { x: 52; anchors.top: files.bottom; anchors.topMargin: 5; visible: row.batch.hidden > 0; text: qsTr("and %1 more").arg(Format.files(row.batch.hidden ?? 0)); color: Theme.textFaint; font.pixelSize: Theme.textXs }
                }
            }
            UiMenu {
                id: menu
                implicitWidth: 240
                UiMenuItem { text: qsTr("Move to the front of the queue"); iconPath: Icons.first; enabled: row.active; onTriggered: root.act("batch_first", row.batch) }
                UiMenuItem { text: qsTr("Try again"); iconPath: Icons.refresh; enabled: row.batch.canRetry; onTriggered: root.act("batch_retry", row.batch) }
                UiMenuItem { text: row.up ? qsTr("Copy the server folder") : qsTr("Open the folder"); iconPath: row.up ? Icons.copy : Icons.folderOpen; onTriggered: row.up ? Desktop.copyText(row.batch.dest) : Desktop.openPath(row.batch.dest) }
                UiMenuSeparator {}
                UiMenuItem { text: row.active ? qsTr("Stop and remove") : qsTr("Remove from the list"); iconPath: Icons.x; destructive: row.active; onTriggered: root.act("batch_remove", row.batch) }
            }
        }
    }
    Label {
        anchors.centerIn: parent
        visible: list.count === 0
        text: root.show === "all" ? qsTr("Drag files from one side to the other") : root.show === "failed" ? qsTr("Nothing has failed") : qsTr("Nothing here")
        color: Theme.textFaint
    }
}
