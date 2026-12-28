import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// The lower part of the card: the queue, the speed and the log. The upper edge can be dragged, a double click
// on it restores the usual height.
Item {
    id: root

    property bool open: false
    property string tab: "list"
    property real chosenHeight: UiSettings.layoutValue("transfersHeight", 0)
    property real maxHeight: 400
    readonly property real openHeight: Math.max(130, Math.min(maxHeight, chosenHeight > 0 ? chosenHeight : 204))
    signal closeRequested()

    implicitHeight: open ? openHeight : 0
    visible: implicitHeight > 0.5
    clip: true
    Behavior on implicitHeight {
        enabled: !Theme.reducedMotion && !grip.pressed
        NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
    }

    Rectangle { width: parent.width; height: 1; color: Theme.border }

    Item {
        width: parent.width
        height: root.openHeight

        Item {
            id: head
            width: parent.width
            height: 41
            UiTabs {
                x: Theme.sp(4)
                variant: "line"
                currentKey: root.tab
                model: [{ key: "list", label: qsTr("Queue"), count: Transfers.activeCount }, { key: "speed", label: qsTr("Speed") }, { key: "log", label: qsTr("Log") }]
                onActivated: key => root.tab = key
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: Theme.sp(3)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                UiButton {
                    visible: root.tab === "log" && log.count > 0
                    implicitHeight: 28
                    variant: "ghost"
                    focusPolicy: Qt.NoFocus
                    text: qsTr("Copy all")
                    onClicked: log.copyAll()
                }
                UiButton {
                    objectName: "clearDone"
                    visible: root.tab === "log" ? log.count > 0 : root.tab === "list" && Transfers.count > Transfers.activeCount
                    implicitHeight: 28
                    variant: "ghost"
                    focusPolicy: Qt.NoFocus
                    text: root.tab === "log" ? qsTr("Clear") : qsTr("Remove finished")
                    onClicked: root.tab === "log" ? log.clear() : Core.call("queue_clear")
                }
                UiSelect {
                    objectName: "queueShow"
                    visible: root.tab === "list" && Transfers.count > 0
                    implicitHeight: 28
                    implicitWidth: 132
                    text: qsTr("Show")
                    currentKey: list.show
                    model: [{ key: "all", label: qsTr("All") }, { key: "active", label: qsTr("Unfinished") }, { key: "failed", label: qsTr("With errors") }, { key: "done", label: qsTr("Finished") }]
                    onActivated: key => list.show = key
                }
                ToolIcon {
                    objectName: "pauseQueue"
                    visible: root.tab === "list" && (Transfers.activeCount > 0 || Transfers.paused)
                    placement: "top"
                    text: Transfers.paused ? qsTr("Start the queue") : qsTr("Pause the queue")
                    iconPath: Transfers.paused ? Icons.play : Icons.pause
                    ink: Transfers.paused ? Theme.warn : hovered ? Theme.text : Theme.textDim
                    onClicked: Core.call("queue_pause", { id: 0, on: !Transfers.paused })
                }
                ToolIcon {
                    objectName: "afterQueue"
                    visible: root.tab === "list"
                    placement: "top"
                    text: qsTr("When the queue is done")
                    iconPath: Icons.power
                    checked: Options.afterQueue !== ""
                    onClicked: after.popup(this, 0, height + 4)
                    UiMenu {
                        id: after
                        implicitWidth: 230
                        Instantiator {
                            model: [{ key: "", label: qsTr("Do nothing") }, { key: "close", label: qsTr("Quit Flux FTP") }, { key: "sleep", label: qsTr("Sleep") },
                                    { key: "hibernate", label: qsTr("Hibernate") }, { key: "shutdown", label: qsTr("Shut down") }]
                            onObjectAdded: (i, o) => after.insertItem(i, o)
                            onObjectRemoved: (i, o) => after.removeItem(o)
                            UiMenuItem {
                                required property var modelData
                                readonly property bool on: Options.afterQueue === modelData.key
                                text: modelData.label
                                iconPath: on ? Icons.check : ""
                                leftPadding: on ? 8 : 32
                                onTriggered: Options.afterQueue = modelData.key
                            }
                        }
                    }
                }
                ToolIcon { text: qsTr("Hide"); placement: "top"; iconPath: Icons.chevronDown; onClicked: root.closeRequested() }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
        }
        Item {
            anchors.fill: parent
            anchors.topMargin: head.height
            TransferList { id: list; anchors.fill: parent; visible: root.tab === "list" }
            SpeedGraph { anchors.fill: parent; anchors.margins: Theme.sp(4); anchors.topMargin: Theme.sp(3); anchors.bottomMargin: Theme.sp(2); visible: root.tab === "speed" }
            LogView { id: log; anchors.fill: parent; visible: root.tab === "log" }
        }
    }

    MouseArea {
        id: grip
        property real startY
        property real startHeight
        width: parent.width
        height: 7
        z: 10
        hoverEnabled: true
        cursorShape: Qt.SplitVCursor
        preventStealing: true
        onPressed: mouse => { startY = mapToItem(null, 0, mouse.y).y; startHeight = root.openHeight }
        onPositionChanged: mouse => { if (pressed) root.chosenHeight = Math.max(130, Math.min(root.maxHeight, startHeight + startY - mapToItem(null, 0, mouse.y).y)) }
        onReleased: UiSettings.setLayoutValue("transfersHeight", root.chosenHeight)
        onDoubleClicked: { root.chosenHeight = 0; UiSettings.setLayoutValue("transfersHeight", 0) }
        Rectangle {
            anchors.centerIn: parent
            width: 36
            height: 4
            radius: 2
            color: grip.pressed ? Theme.ring : Theme.alpha(Theme.text, 0.35)
            opacity: grip.containsMouse || grip.pressed ? 1 : 0
            Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
        }
    }
}
