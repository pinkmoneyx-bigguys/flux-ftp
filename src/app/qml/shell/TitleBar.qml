import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Top of the window: the mark (a click folds the sidebar), the tabs, the tools for both panes and the
// window buttons
Item {
    id: root

    property real railWidth: 48
    property real tabsLeft: 236
    property bool collapsed: false
    property bool logOpen: false
    readonly property alias minimizeButton: buttons.minimizeButton
    readonly property alias maximizeButton: buttons.maximizeButton
    readonly property alias closeButton: buttons.closeButton
    readonly property list<Item> interactiveItems: [logoBtn, strip, tools, buttons.minimizeButton, buttons.maximizeButton, buttons.closeButton]

    signal sidebarToggleRequested()
    signal logRequested()
    signal searchRequested()
    signal filtersRequested()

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
            text: root.collapsed ? qsTr("Expand the sidebar") : qsTr("Collapse the sidebar")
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
            visible: opacity > 0
            Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
            textFormat: Text.StyledText
            text: "<b>Flux</b> FTP"
            color: Theme.text
            font.family: Theme.fontText
            font.pixelSize: Theme.textBase
        }
    }

    // --- Tabs: one per connection. A single one needs no strip, only the plus. --------------------
    Row {
        id: strip
        x: root.tabsLeft
        height: parent.height
        spacing: 2
        readonly property real room: tools.x - x - 40
        readonly property int count: Session.tabs.length

        Repeater {
            model: strip.count > 1 ? strip.count : 0
            AbstractButton {
                id: tab
                required property int index
                readonly property SessionTab session: Session.tabs[index] ?? null
                readonly property bool current: Session.current === session
                objectName: "tab"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(44, Math.min(180, strip.room / strip.count - 2))
                height: 30
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                text: session && session.site ? session.siteName : qsTr("New tab")
                onClicked: Session.index = index
                Accessible.role: Accessible.PageTab
                Accessible.name: text
                Accessible.selected: current
                background: Rectangle {
                    radius: Theme.radiusCtl
                    color: tab.current ? Theme.selected : tab.hovered ? Theme.hover : Theme.alpha(Theme.hover, 0)
                    Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
                }
                contentItem: Item {
                    Item {
                        id: mark
                        x: 10
                        width: 14
                        height: parent.height
                        UiSpinner { anchors.centerIn: parent; size: 12; visible: tab.session !== null && tab.session.status === "connecting" }
                        Rectangle {
                            anchors.centerIn: parent
                            visible: tab.session !== null && tab.session.status !== "connecting"
                            width: 7
                            height: 7
                            radius: 3.5
                            color: tab.session && tab.session.ready ? Theme.success : Theme.alpha(Theme.textDim, 0.4)
                        }
                    }
                    Label {
                        x: 30
                        width: Math.max(0, parent.width - x - (closer.visible ? 28 : 10))
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.text
                        color: tab.current ? Theme.text : Theme.textDim
                        font.weight: tab.current ? Font.Medium : Font.Normal
                        elide: Text.ElideRight
                    }
                    ToolIcon {
                        id: closer
                        objectName: "closeTab"
                        visible: (tab.hovered || hovered || tab.current) && tab.width > 70
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 22
                        implicitHeight: 22
                        iconSize: 11
                        text: qsTr("Close the tab")
                        tip: ""
                        iconPath: Icons.x
                        onClicked: Session.closeTab(tab.index)
                    }
                }
                TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: Session.closeTab(tab.index) }
            }
        }
        ToolIcon {
            objectName: "newTab"
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 30
            implicitHeight: 30
            text: qsTr("New tab")
            tip: text + " (Ctrl+T)"
            iconPath: Icons.plus
            onClicked: Session.newTab()
        }
    }

    // --- Tools -----------------------------------------------------------------------------------
    component Tool: ToolIcon { implicitWidth: 32; implicitHeight: 30; iconSize: 16 }
    Row {
        id: tools
        anchors.right: buttons.left
        anchors.rightMargin: Theme.sp(2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Tool {
            objectName: "compare"
            text: qsTr("Compare the folders")
            iconPath: Icons.compare
            checked: Session.current.compare !== ""
            enabled: Session.ready
            onClicked: compareMenu.popup(this, 0, height + 4)
            UiMenu {
                id: compareMenu
                implicitWidth: 250
                component Choice: UiMenuItem { property bool on; iconPath: on ? Icons.check : ""; leftPadding: on ? 8 : 32 }
                Choice { text: qsTr("Do not compare"); on: Session.current.compare === ""; onTriggered: Session.current.compare = "" }
                Choice { objectName: "compareSize"; text: qsTr("By size"); on: Session.current.compare === "size"; onTriggered: Session.current.compare = "size" }
                Choice { objectName: "compareDate"; text: qsTr("By date"); on: Session.current.compare === "date"; onTriggered: Session.current.compare = "date" }
                UiMenuSeparator {}
                Choice { text: qsTr("Hide identical files"); on: Session.current.hideSame; enabled: Session.current.compare !== ""; onTriggered: Session.current.hideSame = !Session.current.hideSame }
            }
        }
        Tool { objectName: "link"; text: qsTr("Open folders on both sides together"); iconPath: Icons.link; checked: Session.current.linked; enabled: Session.ready; onClicked: Session.current.link(!Session.current.linked) }
        Tool { objectName: "search"; text: qsTr("Find files"); tip: text + " (F3)"; iconPath: Icons.search; onClicked: root.searchRequested() }
        Tool { objectName: "filters"; text: qsTr("Files to leave out"); iconPath: Icons.filter; checked: Options.skip.length > 0; onClicked: root.filtersRequested() }
        Tool { objectName: "logButton"; text: qsTr("Log"); tip: text + " (Ctrl+J)"; iconPath: Icons.terminal; checked: root.logOpen; onClicked: root.logRequested() }
        Item { width: 9; height: 30; Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: Theme.border } }
        Tool { objectName: "disconnect"; text: qsTr("Disconnect"); iconPath: Icons.unplug; enabled: Session.status !== "off"; onClicked: Session.current.disconnect() }
    }
    WindowButtons { id: buttons; anchors.right: parent.right; height: parent.height }
}
