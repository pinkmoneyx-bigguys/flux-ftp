import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// The column on the left: servers in their folders, places on this computer, settings. Folds to a rail of icons.
Item {
    id: root

    property bool collapsed: false
    property var places: []
    property var drives: []
    readonly property real expandedWidth: 236
    readonly property real railWidth: 48

    signal editRequested(var site)
    signal deleteRequested(var site)
    signal importRequested()
    signal exportRequested()

    // --- Servers in folders: rows of {kind: "folder" | "site", …} ---------------------------------
    property var closed: String(UiSettings.layoutValue("closedFolders", "")).split("\n").filter(f => f !== "")
    function fold(folder) {
        closed = closed.includes(folder) ? closed.filter(f => f !== folder) : closed.concat([folder])
        UiSettings.setLayoutValue("closedFolders", closed.join("\n"))
    }
    readonly property var rows: {
        const folders = [...new Set(Session.sites.map(s => s.folder))].filter(f => f !== "").sort((a, b) => a.localeCompare(b))
        const out = []
        for (const f of folders) {
            const open = !closed.includes(f)
            out.push({ kind: "folder", name: f, open })
            if (open)
                Session.sites.filter(s => s.folder === f).forEach(s => out.push({ kind: "site", site: s, deep: true }))
        }
        Session.sites.filter(s => s.folder === "").forEach(s => out.push({ kind: "site", site: s, deep: false }))
        return out
    }
    // Swaps a server with its neighbour in the same folder
    function shift(site, by) {
        const list = Session.sites.slice()
        const same = list.filter(s => s.folder === site.folder)
        const other = same[same.findIndex(s => s.id === site.id) + by]
        if (!other)
            return
        const a = list.findIndex(s => s.id === site.id), b = list.findIndex(s => s.id === other.id)
        const t = list[a]
        list[a] = list[b]
        list[b] = t
        Core.call("sites_arrange", { order: list.map(s => [s.id, s.folder]) }, () => Session.loadSites())
    }
    signal newServerRequested()
    signal settingsRequested()

    implicitWidth: collapsed ? railWidth : expandedWidth
    clip: true
    Behavior on implicitWidth { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }

    component GroupLabel: Label {
        Layout.fillWidth: true
        Layout.preferredHeight: root.collapsed ? 0 : 32
        opacity: root.collapsed ? 0 : 1
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
        Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
        leftPadding: Theme.sp(2)
        color: Theme.alpha(Theme.text, 0.7)
        font.pixelSize: Theme.textXs
        font.weight: Font.Medium
        verticalAlignment: Text.AlignVCenter
    }

    component NavItem: AbstractButton {
        id: item
        property string iconPath
        property bool current: false
        property real indent: 0
        property color ink: current ? Theme.text : Theme.alpha(Theme.text, 0.82)
        property color iconInk: ink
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
            Icon { x: Theme.sp(2) + (root.collapsed ? 0 : item.indent); anchors.verticalCenter: parent.verticalCenter; path: item.iconPath; color: item.iconInk; size: 16; strokeWidth: 1.75 }
            Label {
                x: Theme.sp(2) + 24 + item.indent
                width: Math.max(0, parent.width - x - trail.width - 10)
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.collapsed ? 0 : 1
                Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
                text: item.text
                color: item.ink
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

                GroupLabel {
                    text: qsTr("Servers")
                    ToolIcon {
                        objectName: "serversMenu"
                        anchors.right: parent.right
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.collapsed
                        implicitWidth: 24
                        implicitHeight: 24
                        text: qsTr("Import and export")
                        iconPath: Icons.more
                        onClicked: transferMenu.popup(this, 0, height + 4)
                        UiMenu {
                            id: transferMenu
                            implicitWidth: 260
                            UiMenuItem { objectName: "importSites"; text: qsTr("Import from FileZilla…"); iconPath: Icons.download; onTriggered: root.importRequested() }
                            UiMenuItem { text: qsTr("Export for FileZilla…"); iconPath: Icons.upload; enabled: Session.sites.length > 0; onTriggered: root.exportRequested() }
                        }
                    }
                }
                Repeater {
                    model: root.rows.length
                    Loader {
                        id: slot
                        required property int index
                        readonly property var entry: root.rows[index] ?? ({ kind: "" })
                        Layout.fillWidth: true
                        sourceComponent: entry.kind === "folder" ? folderRow : entry.kind === "site" ? siteRow : null
                    }
                }
                Component {
                    id: folderRow
                    NavItem {
                        readonly property var entry: parent ? parent.entry : ({})
                        text: entry.name ?? ""
                        iconPath: entry.open ? Icons.folderOpen : Icons.folder
                        ink: hovered ? Theme.text : Theme.textDim
                        onClicked: root.fold(entry.name)
                    }
                }
                Component {
                    id: siteRow
                    NavItem {
                        id: server
                        readonly property var entry: parent ? parent.entry : ({})
                        readonly property var site: entry.site ?? Session.blank()
                        readonly property SessionTab tab: Session.tabs.find(t => t.site && t.site.id === site.id && t.status !== "off") ?? null
                        readonly property bool online: tab !== null && tab.ready
                        objectName: "server"
                        text: Session.label(site)
                        iconPath: Icons.server
                        iconInk: site.color !== "" ? Format.siteColor(site.color) : ink
                        indent: entry.deep ? 14 : 0
                        current: tab !== null && tab === Session.current
                        onClicked: Session.open(site, null)
                        onMenuAsked: menu.popup()
                        trailing: [
                            ToolIcon {
                                visible: server.hovered || hovered || menu.visible
                                implicitWidth: 24
                                implicitHeight: 24
                                text: qsTr("Actions")
                                tip: ""
                                iconPath: Icons.more
                                onClicked: menu.popup()
                            },
                            Item {
                                visible: !server.hovered && !menu.visible && server.tab !== null
                                width: 16
                                height: 24
                                UiSpinner { anchors.centerIn: parent; size: 13; visible: server.tab !== null && !server.online }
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
                            UiMenuItem { text: server.tab ? qsTr("Disconnect") : qsTr("Connect"); iconPath: server.tab ? Icons.unplug : Icons.plug; onTriggered: server.tab ? server.tab.disconnect() : Session.open(server.site, null) }
                            UiMenuItem { text: qsTr("Open in a new tab"); iconPath: Icons.plus; onTriggered: Session.open(server.site, null, true) }
                            UiMenuSeparator {}
                            UiMenuItem { objectName: "editServer"; text: qsTr("Edit…"); iconPath: Icons.pencil; onTriggered: root.editRequested(server.site) }
                            UiMenuItem { text: qsTr("Duplicate"); iconPath: Icons.copy; onTriggered: root.editRequested(Object.assign({}, server.site, { id: "", name: qsTr("%1 (copy)").arg(server.text) })) }
                            UiMenuItem { text: qsTr("Move up"); iconPath: Icons.up; onTriggered: root.shift(server.site, -1) }
                            UiMenuItem { text: qsTr("Move down"); iconPath: Icons.chevronDown; onTriggered: root.shift(server.site, 1) }
                            UiMenuSeparator {}
                            UiMenuItem { text: qsTr("Delete"); iconPath: Icons.trash; destructive: true; onTriggered: root.deleteRequested(server.site) }
                        }
                    }
                }
                NavItem { objectName: "addServer"; text: qsTr("New server"); iconPath: Icons.plus; ink: hovered ? Theme.text : Theme.textDim; onClicked: root.newServerRequested() }

                Item { Layout.preferredHeight: root.collapsed ? 10 : 6; Layout.fillWidth: true }
                GroupLabel { text: qsTr("This computer") }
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
                        text: qsTr("Drive %1").arg(modelData.slice(0, 2))
                        iconPath: Icons.drive
                        current: Session.local.path === modelData
                        onClicked: Session.local.open(modelData)
                    }
                }
            }
        }

        NavItem { objectName: "settings"; text: qsTr("Settings"); iconPath: Icons.settings; onClicked: root.settingsRequested() }
    }
}
