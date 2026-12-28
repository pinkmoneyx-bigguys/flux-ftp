import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Верх окна: знак (щелчок складывает боковую колонку), действия и кнопки окна
Item {
    id: root

    property real logoWidth: 236
    property real railWidth: 48
    property bool collapsed: false
    property bool logOpen: false
    readonly property alias minimizeButton: buttons.minimizeButton
    readonly property alias maximizeButton: buttons.maximizeButton
    readonly property alias closeButton: buttons.closeButton
    readonly property list<Item> interactiveItems: [logoBtn, addBtn, offBtn, logBtn, buttons.minimizeButton, buttons.maximizeButton, buttons.closeButton]

    signal sidebarToggleRequested()
    signal newServerRequested()
    signal logRequested()

    implicitHeight: 44

    RowLayout {
        x: root.collapsed ? (root.railWidth - 24) / 2 : Theme.sp(4)
        Behavior on x { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
        height: parent.height
        spacing: Theme.sp(2)

        AbstractButton {
            id: logoBtn
            objectName: "logoButton"
            implicitWidth: 24
            implicitHeight: 24
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            text: root.collapsed ? "Развернуть боковую колонку" : "Свернуть боковую колонку"
            onClicked: root.sidebarToggleRequested()
            Accessible.role: Accessible.Button
            Accessible.name: text
            background: Rectangle {
                radius: Theme.radiusSmall
                color: Theme.primary
                scale: logoBtn.pressed ? 0.92 : logoBtn.hovered ? 1.06 : 1
                Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic } }
            }
            contentItem: Item {
                Icon {
                    anchors.centerIn: parent
                    path: Icons.logo
                    size: 17
                    strokeWidth: 2.5
                    color: Theme.primaryText
                    rotation: root.collapsed ? -90 : 0
                    Behavior on rotation { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
                }
            }
        }
        Text {
            opacity: root.collapsed ? 0 : 1
            Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
            textFormat: Text.StyledText
            text: "<b>Flux</b> FTP"
            color: Theme.text
            font.family: Theme.fontText
            font.pixelSize: Theme.textBase
        }
    }

    Row {
        anchors.right: buttons.left
        anchors.rightMargin: Theme.sp(2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        ToolIcon { id: addBtn; objectName: "newServer"; implicitWidth: 32; implicitHeight: 30; iconSize: 16; text: "Новый сервер"; tip: "Новый сервер (Ctrl+N)"; iconPath: Icons.plus; onClicked: root.newServerRequested() }
        ToolIcon { id: offBtn; objectName: "disconnect"; implicitWidth: 32; implicitHeight: 30; iconSize: 16; text: "Отключиться"; iconPath: Icons.unplug; enabled: Session.status !== "off"; onClicked: Session.disconnect() }
        Item { width: 9; height: 30; Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: Theme.border } }
        ToolIcon { id: logBtn; objectName: "logButton"; implicitWidth: 32; implicitHeight: 30; iconSize: 16; text: "Журнал"; tip: "Журнал (Ctrl+J)"; iconPath: Icons.terminal; checked: root.logOpen; onClicked: root.logRequested() }
    }
    WindowButtons { id: buttons; anchors.right: parent.right; height: parent.height }
}
