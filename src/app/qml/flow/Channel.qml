import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// The strip between the panes and the transfers: this computer on the left, the server on the right, and
// the channel between them.
Item {
    id: channel

    readonly property alias upLane: upLane
    readonly property alias downLane: downLane
    property bool open: false
    signal toggleRequested()

    implicitHeight: 60

    // The point of the scene where files enter the channel: "local" is the left shore, "remote" the right one
    function shore(side) {
        const n = side === "local" ? pcNode : serverNode
        return n.mapToItem(null, n.width / 2, n.height / 2)
    }

    FlowLane {
        id: upLane
        direction: 1
        info: Transfers.up
        tint: Theme.upload
        onArrived: batches => { serverNode.pulse(tint); batches.forEach(Session.show) }
    }
    FlowLane {
        id: downLane
        direction: -1
        info: Transfers.down
        tint: Theme.download
        onArrived: batches => { pcNode.pulse(tint); batches.forEach(Session.show) }
    }
    Connections {
        target: Transfers
        function onProgressed(batch) { Session.show(batch) }
        function onSettled(batch) {
            if (batch.state !== "done" || batch.site !== Transfers.site || Theme.reducedMotion || !channel.Window.window.visible
                    || channel.Window.window.visibility === Window.Minimized) {
                Session.show(batch)
                return
            }
            (batch.direction === "upload" ? upLane : downLane).finish(batch)
        }
    }
    Connections {
        target: Session
        function onCurrentChanged() {
            upLane.reset()
            downLane.reset()
        }
        function onStatusChanged() {
            upLane.reset()
            downLane.reset()
        }
    }
    FrameAnimation {
        running: channel.visible && (upLane.awake || downLane.awake) && !Theme.reducedMotion
        onTriggered: {
            if (upLane.awake) upLane.tick(frameTime)
            if (downLane.awake) downLane.tick(frameTime)
        }
    }
    // without motion the same place, only at once
    Binding { target: upLane; property: "head"; value: Transfers.up.progress ?? 0; when: Theme.reducedMotion }
    Binding { target: upLane; property: "shown"; value: Transfers.up.active > 0 ? 1 : 0; when: Theme.reducedMotion }
    Binding { target: downLane; property: "head"; value: Transfers.down.progress ?? 0; when: Theme.reducedMotion }
    Binding { target: downLane; property: "shown"; value: Transfers.down.active > 0 ? 1 : 0; when: Theme.reducedMotion }

    Rectangle {
        width: parent.width
        height: 1
        color: Theme.border
    }

    ChannelNode {
        id: pcNode
        anchors.verticalCenter: parent.verticalCenter
        x: Theme.sp(4)
        iconPath: Icons.monitor
        lit: downLane.shown > 0.4
        tint: Theme.download
    }
    Column {
        id: pcText
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: pcNode.right
        anchors.leftMargin: Theme.sp(2.5)
        width: Math.min(150, Math.max(pcName.implicitWidth, pcRate.implicitWidth))
        Text {
            id: pcName
            width: parent.width
            textFormat: Text.PlainText
            text: Desktop.computerName
            color: Theme.text
            font.family: Theme.fontText
            font.pixelSize: Theme.textSm
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        RollingText {
            id: pcRate
            text: "↓ " + Format.speed(Transfers.down.speed)
            value: Transfers.down.speed ?? 0
            color: Transfers.down.speed > 0 ? Theme.download : Theme.textFaint
            font.family: Theme.fontMono
            font.pixelSize: 11
        }
    }

    ChannelNode {
        id: serverNode
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: Theme.sp(4)
        iconPath: Icons.server
        lit: upLane.shown > 0.4
        tint: Theme.upload
    }
    Column {
        id: serverText
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: serverNode.left
        anchors.rightMargin: Theme.sp(2.5)
        width: Math.min(170, Math.max(serverRow.implicitWidth, serverRate.implicitWidth))
        Row {
            id: serverRow
            anchors.right: parent.right
            spacing: 5
            Icon {
                id: lock
                anchors.verticalCenter: parent.verticalCenter
                path: Session.encrypted ? Icons.lock : Icons.lockOpen
                size: 11
                strokeWidth: 2.2
                color: Session.encrypted ? Theme.success : Theme.warn
                HoverHandler { id: lockHover }
                UiTooltip {
                    text: Session.encrypted ? qsTr("The connection is encrypted") : qsTr("Not encrypted: others on the network can read the password and the files")
                    shown: lockHover.hovered
                }
            }
            Text {
                width: Math.min(implicitWidth, 154)
                textFormat: Text.PlainText
                text: Session.siteName
                color: Theme.text
                font.family: Theme.fontText
                font.pixelSize: Theme.textSm
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }
        RollingText {
            id: serverRate
            anchors.right: parent.right
            horizontalAlignment: Text.AlignRight
            text: "↑ " + Format.speed(Transfers.up.speed)
            value: Transfers.up.speed ?? 0
            color: Transfers.up.speed > 0 ? Theme.upload : Theme.textFaint
            font.family: Theme.fontMono
            font.pixelSize: 11
        }
    }

    Item {
        id: track
        anchors.left: pcText.right
        anchors.right: serverText.left
        anchors.leftMargin: Theme.sp(4)
        anchors.rightMargin: Theme.sp(4)
        height: parent.height

        // two lanes at once part, a single one runs in the middle
        property real spread: upLane.awake && downLane.awake ? 13 : 0
        Behavior on spread {
            enabled: !Theme.reducedMotion
            NumberAnimation { duration: Theme.durSlow; easing.type: Easing.OutCubic }
        }

        ChannelLine {
            anchors.fill: parent
            upLane: upLane
            downLane: downLane
            spread: track.spread
            drawn: Session.ready ? 1 : 0
            Behavior on drawn {
                enabled: !Theme.reducedMotion
                NumberAnimation { duration: 700; easing.type: Easing.OutCubic }
            }
        }
        Head { lane: upLane; iconPath: Icons.forward; y: track.height / 2 - track.spread - height / 2 }
        Head { lane: downLane; iconPath: Icons.back; y: track.height / 2 + track.spread - height / 2 }
    }

    // The head of the wave: a tile with an arrow, and the percentage beside it
    component Head: Item {
        id: head
        required property FlowLane lane
        property string iconPath
        readonly property real travel: track.width - width

        width: 24
        height: 24
        x: (lane.direction > 0 ? lane.head : 1 - lane.head) * travel
        opacity: Math.min(1, lane.shown * 1.2)
        scale: 0.8 + 0.2 * Math.min(1, lane.shown)
        visible: lane.shown > 0.01

        Rectangle {
            anchors.fill: parent
            radius: 7
            color: Theme.background
            Rectangle {
                anchors.fill: parent
                radius: 7
                color: Theme.alpha(head.lane.tint, 0.2)
                border.width: 1
                border.color: Theme.alpha(head.lane.tint, 0.55)
            }
            Icon {
                anchors.centerIn: parent
                path: head.iconPath
                size: 13
                strokeWidth: 2.4
                color: head.lane.tint
            }
        }
        Text {
            textFormat: Text.PlainText
            // ahead of the head, clear of the wave; close to the shore it moves above
            readonly property bool turned: head.lane.head > 0.88
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: turned ? -20 : 0
            x: turned ? (head.width - width) / 2 : head.lane.direction > 0 ? head.width + 7 : -width - 7
            text: head.lane.info.scanning ? qsTr("counting files") : Math.round(head.lane.head * 100) + "%"
            color: Theme.text
            font.family: Theme.fontMono
            font.pixelSize: 11
            leftPadding: 4
            rightPadding: 4
            Rectangle {
                z: -1
                anchors.fill: parent
                color: Theme.background
            }
            Behavior on anchors.verticalCenterOffset { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutCubic } }
            Behavior on x { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutCubic } }
        }
    }
}
