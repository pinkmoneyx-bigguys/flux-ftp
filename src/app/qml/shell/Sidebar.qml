import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Колонка слева: серверы, места на этом ПК и настройки. Сворачивается до полоски значков.
Item {
    id: root

    property bool collapsed: false
    property var places: []
    property var drives: []
    readonly property real expandedWidth: 236
    readonly property real railWidth: 48

    signal editRequested(var site)
    signal newServerRequested()
    signal settingsRequested()

    implicitWidth: collapsed ? railWidth : expandedWidth
    clip: true
    Behavior on implicitWidth { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }

    component GroupLabel: Text {
        Layout.fillWidth: true
        Layout.preferredHeight: root.collapsed ? 0 : 32
        opacity: root.collapsed ? 0 : 1
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
        Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
        leftPadding: Theme.sp(2)
        color: Theme.alpha(Theme.text, 0.7)
        font.family: Theme.fontText
        font.pixelSize: Theme.textXs
        font.weight: Font.Medium
        verticalAlignment: Text.AlignVCenter
    }

    component NavItem: AbstractButton {
        id: item
        property string iconPath
        property bool current: false
        property color ink: current ? Theme.text : Theme.alpha(Theme.text, 0.82)
        property alias trailing: trail.data
        signal menuAsked()

        Layout.fillWidth: true
        implicitHeight: 32
        focusPolicy: Qt.TabFocus
        hoverEnabled: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: item.clicked()

        background: Rectangle {
            radius: Theme.radiusRow
            color: item.current ? Theme.selected : item.hovered ? Theme.hover : Theme.alpha(Theme.hover, 0)
            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
            border.width: item.visualFocus ? 2 : 0
            border.color: Theme.ring
        }
        contentItem: Item {
            Icon { x: Theme.sp(2); anchors.verticalCenter: parent.verticalCenter; path: item.iconPath; color: item.ink; size: 16; strokeWidth: 1.75 }
            Text {
                x: Theme.sp(2) + 24
                width: Math.max(0, parent.width - x - trail.width - 10)
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.collapsed ? 0 : 1
                Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
                text: item.text
                color: item.ink
                font.family: Theme.fontText
                font.pixelSize: Theme.textSm
                font.weight: item.current ? Font.Medium : Font.Normal
                elide: Text.ElideRight
            }
            Row {
                id: trail
                visible: !root.collapsed
                anchors.right: parent.right
                anchors.rightMargin: Theme.sp(1.5)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: item.menuAsked() }
        UiTooltip { text: item.text; placement: "right"; shown: root.collapsed && item.hovered }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.sp(2)
        anchors.topMargin: 0
        spacing: 2

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: column.implicitHeight
            interactive: false
            clip: true
            SmoothWheel { step: 100 }

            ColumnLayout {
                id: column
                width: scroll.width
                spacing: 2

                GroupLabel { text: "Серверы" }
                Repeater {
                    model: Session.sites
                    NavItem {
                        id: server
                        required property var modelData
                        required property int index
                        readonly property bool mine: Session.site !== null && Session.site.id === modelData.id
                        readonly property bool online: mine && Session.ready
                        objectName: "server"
                        text: Session.label(modelData)
                        iconPath: Icons.server
                        current: mine && Session.status !== "off"
                        onClicked: if (!current) Session.connectTo(modelData, null)
                        onMenuAsked: menu.popup()
                        trailing: [
                            ToolIcon {
                                visible: server.hovered || hovered || menu.visible
                                implicitWidth: 24
                                implicitHeight: 24
                                text: "Действия"
                                tip: ""
                                iconPath: Icons.more
                                onClicked: menu.popup()
                            },
                            Item {
                                visible: !server.hovered && !menu.visible && server.current
                                width: 16
                                height: 24
                                UiSpinner { anchors.centerIn: parent; size: 13; visible: server.current && !server.online }
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: server.online
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: Theme.success
                                }
                            }
                        ]
                        UiMenu {
                            id: menu
                            UiMenuItem { text: server.current ? "Отключиться" : "Подключиться"; iconPath: server.current ? Icons.unplug : Icons.plug; onTriggered: server.current ? Session.disconnect() : Session.connectTo(server.modelData, null) }
                            UiMenuItem { text: "Изменить"; iconPath: Icons.pencil; onTriggered: root.editRequested(server.modelData) }
                        }
                    }
                }
                NavItem { objectName: "addServer"; text: "Новый сервер"; iconPath: Icons.plus; ink: hovered ? Theme.text : Theme.textDim; onClicked: root.newServerRequested() }

                Item { Layout.preferredHeight: root.collapsed ? 10 : 6; Layout.fillWidth: true }
                GroupLabel { text: "Этот компьютер" }
                Repeater {
                    model: root.places
                    NavItem {
                        required property var modelData
                        objectName: "place_" + modelData.key
                        text: modelData.name
                        iconPath: ({ desktop: Icons.monitor, downloads: Icons.download, documents: Icons.docText, pictures: Icons.image })[modelData.key]
                        current: Session.local.path === modelData.path
                        onClicked: Session.local.open(modelData.path)
                    }
                }
                Repeater {
                    model: root.drives
                    NavItem {
                        required property var modelData
                        text: "Диск " + modelData.slice(0, 2)
                        iconPath: Icons.drive
                        current: Session.local.path === modelData
                        onClicked: Session.local.open(modelData)
                    }
                }
            }
        }

        NavItem { objectName: "settings"; text: "Настройки"; iconPath: Icons.settings; onClicked: root.settingsRequested() }
    }
}
