import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Нижняя часть карточки: передачи, скорость и журнал. Верхний край тянется, двойной щелчок по нему
// возвращает обычную высоту.
Item {
    id: root

    property bool open: false
    property string tab: "list"
    property real chosenHeight: UiSettings.layoutValue("transfersHeight", 0)
    property real maxHeight: 400
    readonly property real openHeight: Math.max(130, Math.min(maxHeight, chosenHeight > 0 ? chosenHeight : 204))
    signal errorsRequested(var batch)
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
                model: [{ key: "list", label: "Передачи", count: Transfers.activeCount }, { key: "speed", label: "Скорость" }, { key: "log", label: "Журнал" }]
                onActivated: key => root.tab = key
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: Theme.sp(3)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                UiButton {
                    visible: root.tab === "log" || (root.tab === "list" && Transfers.count > Transfers.activeCount)
                    implicitHeight: 28
                    variant: "ghost"
                    focusPolicy: Qt.NoFocus
                    text: root.tab === "log" ? "Очистить" : "Убрать завершённые"
                    onClicked: root.tab === "log" ? log.clear() : Transfers.dismissSettled()
                }
                ToolIcon { text: "Свернуть"; placement: "top"; iconPath: Icons.chevronDown; onClicked: root.closeRequested() }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
        }
        Item {
            anchors.fill: parent
            anchors.topMargin: head.height
            TransferList { anchors.fill: parent; visible: root.tab === "list"; onErrorsRequested: batch => root.errorsRequested(batch) }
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
