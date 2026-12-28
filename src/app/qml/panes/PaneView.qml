import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// A whole file pane: the path with its buttons, the tree of folders, the filter, the table, what went wrong,
// and the floating bar with actions for the selection.
Item {
    id: root

    required property string side
    required property DragLayer dnd
    readonly property bool isLocal: side === "local"
    readonly property FilePane pane: Session.pane(side)
    readonly property FolderTree tree: isLocal ? Session.localTree : Session.remoteTree
    readonly property alias table: table
    readonly property bool dropHere: (dnd.active && dnd.target !== null && dnd.target.side === side && dnd.target.node < 0) || external.containsDrag
    readonly property bool canDrop: pane.ready && !pane.atDrives

    signal deleteRequested()
    signal openRequested(int row)
    signal rightsRequested()
    signal bookmarkRequested()

    function send(items, more) { Session.current.send(side, items ?? pane.selectedItems(), more) }
    function focusList() { table.list.forceActiveFocus() }
    function editPath() { crumbs.edit() }
    function openFilter() { filterBar.open = true; filterInput.field.forceActiveFocus() }
    function rename() { table.beginRename(pane.currentRow) }
    function edit() {
        const item = pane.itemAt(pane.currentRow)
        if (item.kind !== "file" && item.kind !== "link")
            return
        if (!isLocal)
            Session.edit(item)
        else
            Desktop.edit(item.path, Options.values.editor)
    }
    // What a drop at this point of the scene would go to
    function targetAt(at) {
        const t = treeView.mapFromItem(null, at.x, at.y)
        if (treeBox.visible && t.x >= 0 && t.x < treeView.width && t.y >= 0 && t.y < treeView.height) {
            const node = treeView.rowAt(t.y)
            return node < 0 ? null : { side, path: tree.pathAt(node), row: -1, node }
        }
        const row = table.rowAt(table.mapFromItem(null, at.x, at.y).y)
        const kind = row >= 0 ? pane.itemAt(row).kind : ""
        if (kind === "dir" || kind === "drive")
            return { side, path: pane.itemAt(row).path, row, node: -1 }
        return canDrop ? { side, path: pane.path, row: -1, node: -1 } : null
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 44

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.sp(2.5)
                anchors.rightMargin: Theme.sp(2.5)
                spacing: 2
                ToolIcon { objectName: root.side + "Back"; text: qsTr("Back"); tip: text + " (Alt+←)"; iconPath: Icons.back; enabled: root.pane.canGoBack; onClicked: root.pane.back() }
                ToolIcon { objectName: root.side + "Up"; text: qsTr("Up one level"); tip: text + " (Backspace)"; iconPath: Icons.up; enabled: root.pane.canGoUp; onClicked: root.pane.up() }
                Crumbs {
                    id: crumbs
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    pane: root.pane
                    rootIcon: root.isLocal ? Icons.monitor : Icons.server
                    rootName: root.isLocal ? qsTr("This computer") : Session.siteName
                    onDone: root.focusList()
                }
                ToolIcon { objectName: root.side + "Filter"; text: qsTr("Quick filter"); tip: text + " (Ctrl+F)"; iconPath: Icons.search; checked: filterBar.open; onClicked: filterBar.open ? filterBar.close() : root.openFilter() }
                ToolIcon { objectName: root.side + "NewFolder"; text: qsTr("New folder"); tip: text + " (F7)"; iconPath: Icons.folderPlus; enabled: root.canDrop; onClicked: root.pane.createFolder() }
                ToolIcon {
                    visible: !root.isLocal
                    objectName: "bookmarks"
                    text: qsTr("Bookmarks")
                    iconPath: Icons.bookmark
                    onClicked: bookmarks.popup(this, 0, height + 4)
                    UiMenu {
                        id: bookmarks
                        implicitWidth: 260
                        readonly property var list: Session.site ? Session.site.bookmarks : []
                        UiMenuItem { text: qsTr("Bookmark these folders…"); iconPath: Icons.plus; onTriggered: root.bookmarkRequested() }
                        UiMenuSeparator { visible: bookmarks.list.length > 0; height: visible ? implicitHeight : 0 }
                        Instantiator {
                            model: bookmarks.list
                            onObjectAdded: (i, o) => bookmarks.insertItem(i + 2, o)
                            onObjectRemoved: (i, o) => bookmarks.removeItem(o)
                            UiMenuItem {
                                id: mark
                                required property var modelData
                                required property int index
                                text: modelData.name
                                iconPath: Icons.bookmark
                                rightPadding: 32
                                onTriggered: {
                                    if (modelData.local !== "") Session.local.open(modelData.local)
                                    if (modelData.remote !== "") Session.remote.open(modelData.remote)
                                }
                                ToolIcon {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitWidth: 24
                                    implicitHeight: 24
                                    visible: mark.highlighted
                                    iconSize: 12
                                    text: qsTr("Remove")
                                    tip: ""
                                    iconPath: Icons.x
                                    onClicked: { bookmarks.close(); Session.saveSite(Object.assign({}, Session.site, { bookmarks: bookmarks.list.filter((b, i) => i !== mark.index) }), null) }
                                }
                            }
                        }
                    }
                }
                ToolIcon {
                    objectName: root.side + "Refresh"
                    text: qsTr("Refresh")
                    tip: text + " (F5)"
                    iconPath: Icons.refresh
                    onClicked: { root.pane.refresh(); if (!Theme.reducedMotion) spin.restart() }
                    RotationAnimation on rotation { id: spin; running: false; from: 0; to: 360; duration: 600; easing.type: Easing.OutCubic }
                }
            }
            // loading: a short light runs along the lower border
            Rectangle {
                id: line
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Theme.border
                clip: true
                Rectangle {
                    width: 140
                    height: 1
                    opacity: slow.shown ? 1 : 0
                    Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.5; color: Theme.text }
                        GradientStop { position: 1; color: "transparent" }
                    }
                    NumberAnimation on x { running: slow.shown && !Theme.reducedMotion; from: -140; to: line.width; duration: 1000; loops: Animation.Infinite; easing.type: Easing.InOutSine }
                }
            }
            // quick answers do not flicker
            Timer {
                id: slow
                property bool shown: false
                interval: 160
                running: root.pane.loading
                onTriggered: shown = true
                onRunningChanged: if (!running && !root.pane.loading) shown = false
            }
        }

        Item {
            id: treeBox
            property real chosen: UiSettings.layoutValue("treeHeight", 150)
            readonly property bool open: Options.values.tree && root.tree !== null && root.pane.ready
            Layout.fillWidth: true
            Layout.preferredHeight: open ? Math.round(Math.max(60, Math.min(chosen, root.height * 0.36))) : 0
            visible: Layout.preferredHeight > 0.5
            clip: true
            Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion && !treeGrip.pressed; NumberAnimation { duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
            TreeView {
                id: treeView
                anchors.fill: parent
                anchors.bottomMargin: 1
                pane: root.pane
                tree: root.tree
                side: root.side
                dnd: root.dnd
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
            MouseArea {
                id: treeGrip
                property real from
                property real start
                anchors.bottom: parent.bottom
                width: parent.width
                height: 6
                cursorShape: Qt.SplitVCursor
                preventStealing: true
                onPressed: e => { from = mapToItem(root, 0, e.y).y; start = treeBox.height }
                onPositionChanged: e => { if (pressed) treeBox.chosen = Math.max(60, start + mapToItem(root, 0, e.y).y - from) }
                onReleased: UiSettings.setLayoutValue("treeHeight", treeBox.chosen)
            }
        }

        Item {
            id: filterBar
            property bool open: false
            function close() { open = false; root.pane.filter = ""; root.focusList() }
            Layout.fillWidth: true
            Layout.preferredHeight: open ? 46 : 0
            clip: true
            visible: Layout.preferredHeight > 0.5
            Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
            UiInput {
                id: filterInput
                x: Theme.sp(3)
                y: 7
                width: parent.width - Theme.sp(6)
                iconPath: Icons.search
                placeholderText: qsTr("Part of a name, or a mask such as *.jpg")
                onTextChanged: root.pane.filter = text
                onAccepted: root.focusList()
                field.Keys.onDownPressed: root.focusList()
                field.Keys.onEscapePressed: filterBar.close()
            }
            Connections {
                target: root.pane
                function onFilterChanged() { if (root.pane.filter !== filterInput.text) filterInput.text = root.pane.filter }
            }
        }

        // A long job on the server, and the button that stops it
        Rectangle {
            id: jobBar
            readonly property bool open: root.pane.job.id !== undefined
            property var shown: ({})
            Connections { target: root.pane; function onJobChanged() { if (root.pane.job.id !== undefined) jobBar.shown = root.pane.job } }
            Layout.fillWidth: true
            Layout.preferredHeight: open ? 38 : 0
            visible: Layout.preferredHeight > 0.5
            clip: true
            color: Theme.alpha(Theme.muted, 0.5)
            Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; SequentialAnimation { PauseAnimation { duration: jobBar.open ? 250 : 0 } NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutCubic } } }
            RowLayout {
                x: Theme.sp(4)
                width: parent.width - Theme.sp(6)
                height: 38
                spacing: 8
                UiSpinner { size: 14; visible: jobBar.open }
                Label { text: jobBar.shown.kind === "rights" ? qsTr("Changing permissions: %1").arg(jobBar.shown.done ?? 0) : qsTr("Deleting: %1").arg(jobBar.shown.done ?? 0) }
                Label { Layout.fillWidth: true; text: jobBar.shown.name ?? ""; color: Theme.textDim; elide: Text.ElideMiddle }
                UiButton { objectName: "stopJob"; variant: "ghost"; implicitHeight: 28; text: qsTr("Stop"); onClicked: root.pane.stopJob() }
            }
        }

        // What went wrong
        Rectangle {
            id: notice
            property string text: ""
            readonly property bool open: root.pane.notice !== ""
            Connections { target: root.pane; function onNoticeChanged() { if (root.pane.notice !== "") notice.text = root.pane.notice } }
            Layout.fillWidth: true
            Layout.preferredHeight: open ? Math.max(38, noticeText.implicitHeight + 18) : 0
            visible: Layout.preferredHeight > 0.5
            clip: true
            color: Theme.alpha(Theme.error, 0.1)
            Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
            RowLayout {
                x: Theme.sp(4)
                width: parent.width - Theme.sp(6)
                height: parent.height
                spacing: 8
                Icon { path: Icons.alert; size: 15; strokeWidth: 1.9; color: Theme.error }
                Label { id: noticeText; Layout.fillWidth: true; text: notice.text; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
                ToolIcon { text: qsTr("Close"); iconPath: Icons.x; iconSize: 13; onClicked: root.pane.notice = "" }
            }
        }

        FileTable {
            id: table
            Layout.fillWidth: true
            Layout.fillHeight: true
            pane: root.pane
            side: root.side
            dnd: root.dnd
            externalRow: external.row
            onActivated: row => root.openRequested(row)
            onMenuRequested: at => menu.popup(table, at.x, at.y)
        }
    }

    // The outline of the pane while files can be dropped into its open folder
    Rectangle {
        anchors.fill: parent
        anchors.margins: 5
        radius: Theme.radiusCtl
        color: Theme.alpha(root.isLocal ? Theme.download : Theme.upload, 0.05)
        border.width: 1.5
        border.color: Theme.alpha(root.isLocal ? Theme.download : Theme.upload, 0.7)
        opacity: root.dropHere && table.dropRow < 0 ? 1 : 0
        scale: opacity > 0 || Theme.reducedMotion ? 1 : 0.99
        visible: opacity > 0
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
    }

    // Files from Explorer go to the server
    DropArea {
        id: external
        property int row: -1
        anchors.fill: parent
        enabled: !root.isLocal && Session.ready
        keys: ["text/uri-list"]
        onPositionChanged: drag => {
            const r = table.rowAt(mapToItem(table, drag.x, drag.y).y)
            row = r >= 0 && root.pane.itemAt(r).kind === "dir" ? r : -1
        }
        onExited: row = -1
        onDropped: drop => {
            const dest = row >= 0 ? root.pane.itemAt(row).path : root.pane.path
            row = -1
            drop.accept(Qt.CopyAction)
            Core.call("local_inspect", { paths: Desktop.localPaths(drop.urls) }, items => {
                if (items && items.length > 0)
                    Session.current.send("local", items, { dest })
            })
        }
    }

    // --- Actions for the selection: a bar that rises from below ----------------------------------
    Item {
        id: actions
        readonly property bool open: root.pane.selectedCount > 0 && !root.pane.atDrives && !root.dnd.active && !table.editing
        // the numbers stay as they were while the bar hides
        property int count: 0
        property real bytes: 0
        Connections {
            target: root.pane
            function onSelectionChanged() {
                if (root.pane.selectedCount > 0) {
                    actions.count = root.pane.selectedCount
                    actions.bytes = root.pane.selectedSize
                }
            }
        }
        // on the right: the name of a row under the bar stays in view
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: root.height - height - (open ? 12 : 2)
        width: bar.width
        height: 42
        opacity: open ? 1 : 0
        visible: opacity > 0
        Behavior on y { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }

        Rectangle { anchors.fill: bar; anchors.topMargin: 4; anchors.bottomMargin: -6; anchors.leftMargin: -2; anchors.rightMargin: -2; radius: bar.radius + 2; color: Theme.shadow(0.35) }
        Rectangle {
            id: bar
            height: parent.height
            width: Math.min(root.width - 24, barRow.implicitWidth + 18)
            radius: Theme.radiusCtl + 3
            color: Theme.popover
            border.width: 1
            border.color: Theme.border
            MouseArea { anchors.fill: parent }

            RowLayout {
                id: barRow
                anchors.fill: parent
                anchors.leftMargin: 13
                anchors.rightMargin: 5
                spacing: 4
                Label {
                    Layout.rightMargin: 8
                    text: Format.objects(actions.count) + (actions.bytes > 0 ? "  " + Format.size(actions.bytes) : "")
                    color: Theme.textDim
                }
                ToolIcon { objectName: root.side + "Rename"; placement: "top"; text: qsTr("Rename"); tip: text + " (F2)"; iconPath: Icons.pencil; enabled: actions.count === 1; onClicked: root.rename() }
                ToolIcon { objectName: root.side + "Delete"; placement: "top"; text: root.isLocal ? qsTr("Move to the recycle bin") : qsTr("Delete"); tip: text + " (Del)"; iconPath: Icons.trash; onClicked: root.deleteRequested() }
                UiButton {
                    objectName: root.side + "Send"
                    visible: Session.ready
                    Layout.leftMargin: 4
                    focusPolicy: Qt.NoFocus
                    iconPath: root.isLocal ? Icons.upload : Icons.download
                    text: root.isLocal ? qsTr("Upload") : qsTr("Download")
                    onClicked: root.send()
                }
            }
        }
    }

    UiMenu {
        id: menu
        implicitWidth: 268
        readonly property bool any: root.pane.selectedCount > 0
        readonly property bool files: any && !root.pane.atDrives
        readonly property var item: visible ? root.pane.itemAt(root.pane.currentRow) : ({})
        readonly property bool isFile: item.kind === "file"
        UiMenuItem { text: root.isLocal ? qsTr("Upload") : qsTr("Download"); iconPath: root.isLocal ? Icons.upload : Icons.download; shortcut: "Ctrl+Enter"; enabled: menu.files && Session.ready; onTriggered: root.send() }
        UiMenuItem { objectName: root.side + "Hold"; text: qsTr("Add to the queue without starting"); iconPath: Icons.queue; enabled: menu.files && Session.ready; onTriggered: root.send(null, { hold: true }) }
        UiMenuSeparator {}
        UiMenuItem { text: qsTr("Open"); iconPath: Icons.folderOpen; shortcut: "Enter"; enabled: menu.any && (!menu.isFile || root.isLocal); onTriggered: menu.isFile ? Desktop.openPath(menu.item.path) : root.pane.open(menu.item.path) }
        UiMenuItem { objectName: root.side + "Edit"; text: root.isLocal ? qsTr("Edit") : qsTr("View or edit"); iconPath: Icons.docText; shortcut: "F4"; enabled: menu.any && menu.isFile; onTriggered: root.edit() }
        UiMenuItem { visible: root.isLocal; height: visible ? implicitHeight : 0; text: qsTr("Show in Explorer"); iconPath: Icons.open; enabled: menu.any; onTriggered: Desktop.reveal(menu.item.path) }
        UiMenuSeparator {}
        UiMenuItem { text: qsTr("New folder"); iconPath: Icons.folderPlus; shortcut: "F7"; enabled: root.canDrop; onTriggered: root.pane.createFolder() }
        UiMenuItem { text: qsTr("New file"); iconPath: Icons.filePlus; shortcut: "Shift+F7"; enabled: root.canDrop; onTriggered: root.pane.createFile() }
        UiMenuItem { text: qsTr("Rename"); iconPath: Icons.pencil; shortcut: "F2"; enabled: root.pane.selectedCount === 1 && !root.pane.atDrives; onTriggered: root.rename() }
        UiMenuItem { text: root.isLocal ? qsTr("Move to the recycle bin") : qsTr("Delete"); iconPath: Icons.trash; shortcut: "Del"; destructive: true; enabled: menu.files; onTriggered: root.deleteRequested() }
        UiMenuSeparator {}
        UiMenuItem { objectName: "rights"; visible: !root.isLocal; height: visible ? implicitHeight : 0; text: qsTr("Permissions…"); iconPath: Icons.shield; enabled: menu.files; onTriggered: root.rightsRequested() }
        UiMenuItem { text: qsTr("Copy path"); iconPath: Icons.copy; enabled: menu.any; onTriggered: Desktop.copyText(root.pane.selectedItems().map(i => i.path).join("\n")) }
        UiMenuItem { visible: !root.isLocal; height: visible ? implicitHeight : 0; text: qsTr("Copy link"); iconPath: Icons.link; enabled: menu.any; onTriggered: Desktop.copyText(root.pane.selectedItems().map(i => Session.linkTo(i.path)).join("\n")) }
        UiMenuSeparator {}
        UiMenuItem { visible: root.pane.compareMode !== ""; height: visible ? implicitHeight : 0; objectName: root.side + "Different"; text: qsTr("Select new and changed"); iconPath: Icons.compare; onTriggered: root.pane.selectDifferent() }
        UiMenuItem { text: qsTr("Select all"); iconPath: Icons.list; shortcut: "Ctrl+A"; onTriggered: root.pane.selectAll() }
        UiMenuItem { text: qsTr("Invert selection"); iconPath: Icons.swap; shortcut: "Ctrl+I"; onTriggered: root.pane.invertSelection() }
    }
}
