import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// The file table of a pane: a header that sorts and resizes, rows, selection by mouse and keyboard, renaming
// in place. A single area over the list handles the mouse, so that a drag survives a refresh of the list.
Item {
    id: root

    required property FilePane pane
    required property string side
    required property DragLayer dnd
    readonly property alias list: list
    readonly property bool editing: editor.visible
    readonly property int rowHeight: 34
    readonly property int hovered: mouse.containsMouse && !dnd.active ? mouse.row : -1
    // the folder the dragged files are held over
    readonly property int dropRow: (dnd.active && dnd.target && dnd.target.side === side) ? dnd.target.row : externalRow
    property int externalRow: -1

    // --- Columns ---------------------------------------------------------------------------------
    readonly property var columnNames: ({ size: qsTr("Size"), modified: qsTr("Modified"), type: qsTr("Type"), perms: qsTr("Permissions"), owner: qsTr("Owner") })
    readonly property var columnOrder: side === "remote" ? ["size", "modified", "perms", "type", "owner"] : ["size", "modified", "type"]
    property var wanted: UiSettings.layoutValue(side + "Shown", side === "remote" ? "size modified perms" : "size modified").split(" ")
    property var widths: Object.assign({ size: 78, modified: 124, type: 76, perms: 92, owner: 96 }, UiSettings.columnWidths(side))
    // the ones that fit: the name keeps its room, the last columns give way first
    readonly property var shown: {
        const out = {}
        let left = width - Theme.sp(8) - 34 - 150
        for (const key of columnOrder) {
            if (!wanted.includes(key))
                continue
            left -= widths[key] + 14
            if (left < 0)
                break
            out[key] = true
        }
        return out
    }
    function toggleColumn(key) {
        wanted = wanted.includes(key) ? wanted.filter(k => k !== key) : wanted.concat([key])
        UiSettings.setLayoutValue(side + "Shown", wanted.join(" "))
    }
    function resizeColumn(key, to) {
        const next = Object.assign({}, widths)
        next[key] = Math.round(Math.max(48, Math.min(320, to)))
        widths = next
    }

    signal activated(int row)
    signal menuRequested(point at)

    function rowAt(y) {
        const p = y - list.y + list.contentY - list.originY
        const r = Math.floor(p / rowHeight)
        return p >= 0 && r < list.count ? r : -1
    }
    // Middle of a row's tile in the scene; null when the row is out of view
    function tilePoint(row) {
        const y = row * rowHeight + list.originY - list.contentY + rowHeight / 2
        if (row < 0 || y < 0 || y > list.height)
            return null
        return list.mapToItem(null, Theme.sp(4) + 12, y)
    }
    function reveal(row) {
        if (row < 0)
            return
        list.positionViewAtIndex(row, ListView.Contain)
        // the last row rises above the action bar
        const under = (row + 1) * rowHeight + list.originY - list.contentY - (list.height - list.bottomMargin)
        if (list.bottomMargin > 0 && under > 0)
            list.contentY += under
    }
    function beginRename(row) {
        if (row < 0 || pane.atDrives)
            return
        const item = pane.itemAt(row)
        reveal(row)
        editor.row = row
        editor.text = item.name
        editor.visible = true
        editor.forceActiveFocus()
        const dot = item.name.lastIndexOf(".")
        editor.select(0, dot > 0 && item.kind === "file" ? dot : item.name.length)
    }

    Connections {
        target: root.pane
        function onRenameRequested(row) { Qt.callLater(root.beginRename, row) }
        function onNavigated(direction) {
            list.positionViewAtBeginning()
            root.reveal(root.pane.currentRow)
            entrance.play(direction)
        }
    }
    // The list comes in from where we are going: from the right when deeper, from the left when outwards
    ParallelAnimation {
        id: entrance
        property real from: 0
        function play(direction) {
            if (Theme.reducedMotion)
                return
            from = direction * 22
            restart()
        }
        NumberAnimation { target: shift; property: "x"; from: entrance.from; to: 0; duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
        NumberAnimation { target: shift; property: "y"; from: entrance.from === 0 ? 8 : 0; to: 0; duration: Theme.durMed; easing.type: Easing.OutCubic }
        NumberAnimation { target: list; property: "opacity"; from: 0; to: 1; duration: Theme.durFast }
    }

    component HeadCell: AbstractButton {
        id: hc
        property string key
        property bool alignRight: false
        readonly property bool resizable: key !== "name"
        visible: key === "name" || root.shown[key] === true
        text: root.columnNames[key] ?? ""
        Layout.preferredWidth: resizable ? root.widths[key] : -1
        readonly property bool sorted: root.pane.sortKey === key
        Layout.fillHeight: true
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        onClicked: root.pane.sortBy(key)
        Accessible.role: Accessible.ColumnHeader
        Accessible.name: text
        background: null
        contentItem: RowLayout {
            spacing: 4
            layoutDirection: hc.alignRight ? Qt.RightToLeft : Qt.LeftToRight
            Label {
                Layout.maximumWidth: Math.max(10, hc.width - 16)
                text: hc.text
                color: hc.hovered || hc.sorted ? Theme.text : Theme.textFaint
                Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
                font.pixelSize: Theme.textXs
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Icon {
                opacity: hc.sorted ? 1 : 0
                path: Icons.chevronUp
                size: 12
                strokeWidth: 2.25
                color: Theme.text
                rotation: hc.sorted && root.pane.sortDescending ? 180 : 0
                Behavior on rotation { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutCubic } }
                Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
            }
            Item { Layout.fillWidth: true }
        }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: columnMenu.popup() }
        // the left edge pulls the width: the name column takes what is left over
        MouseArea {
            visible: hc.resizable
            x: -10
            width: 9
            height: parent.height
            cursorShape: Qt.SplitHCursor
            preventStealing: true
            property real from
            property real start
            onPressed: e => { from = mapToItem(root, e.x, 0).x; start = root.widths[hc.key] }
            onPositionChanged: e => { if (pressed) root.resizeColumn(hc.key, start + from - mapToItem(root, e.x, 0).x) }
            onReleased: UiSettings.setColumnWidths(root.side, root.widths)
        }
    }
    UiMenu {
        id: columnMenu
        Instantiator {
            model: root.columnOrder
            onObjectAdded: (i, o) => columnMenu.insertItem(i, o)
            onObjectRemoved: (i, o) => columnMenu.removeItem(o)
            UiMenuItem {
                required property string modelData
                readonly property bool on: root.wanted.includes(modelData)
                text: root.columnNames[modelData]
                iconPath: on ? Icons.check : ""
                leftPadding: on ? 8 : 32
                onTriggered: root.toggleColumn(modelData)
            }
        }
    }

    component Cell: Label {
        property string key
        visible: root.shown[key] === true
        Layout.preferredWidth: root.widths[key]
        color: Theme.textDim
        font.pixelSize: Theme.textXs
        elide: Text.ElideRight
    }

    Rectangle {
        id: header
        width: parent.width
        height: 30
        color: Theme.light ? "#FAFAFA" : "#111111"
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.sp(4) + 34
            anchors.rightMargin: Theme.sp(4)
            spacing: 14
            HeadCell { text: qsTr("Name"); key: "name"; Layout.fillWidth: true }
            HeadCell { key: "size"; alignRight: true }
            HeadCell { key: "modified" }
            HeadCell { key: "perms"; visible: root.shown.perms === true }
            HeadCell { key: "type" }
            HeadCell { key: "owner"; visible: root.shown.owner === true }
        }
    }

    ListView {
        id: list
        objectName: root.side + "List"
        anchors.fill: parent
        anchors.topMargin: header.height
        model: root.pane
        clip: true
        interactive: false
        activeFocusOnTab: true
        reuseItems: false
        cacheBuffer: 360
        bottomMargin: root.pane.selectedCount > 0 ? 60 : 0
        transform: Translate { id: shift }

        SmoothWheel { step: 144 }
        ScrollBar.vertical: ScrollBar {
            id: bar
            policy: ScrollBar.AsNeeded
            width: 10
            padding: 2
            z: 6
            contentItem: Rectangle {
                radius: 3
                color: Theme.alpha(Theme.text, bar.pressed ? 0.4 : bar.hovered ? 0.3 : 0.16)
                opacity: bar.size < 1 ? 1 : 0
                Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
            }
        }

        add: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.durMed }
            NumberAnimation { property: "scale"; from: 0.98; to: 1; duration: Theme.durMed; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "opacity"; to: 0; duration: Theme.durFast }
        }
        move: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { properties: "y"; duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
        }
        displaced: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { properties: "y"; duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
            // an interrupted entrance must not leave a row half transparent
            NumberAnimation { properties: "opacity,scale"; to: 1; duration: Theme.durFast }
        }

        delegate: Item {
            id: rowItem
            required property int index
            required property string name
            required property string kind
            required property string category
            required property real size
            required property real modified
            required property string perms
            required property string owner
            required property string mark
            required property bool isHidden
            required property bool selected
            required property bool fresh
            readonly property bool isDrop: root.dropRow === index
            readonly property bool isHovered: root.hovered === index

            width: ListView.view.width
            height: root.rowHeight

            Accessible.role: Accessible.Row
            Accessible.name: name
            Accessible.selected: selected

            Rectangle {
                anchors.fill: parent
                color: rowItem.isDrop ? Theme.alpha(Theme.info, 0.16)
                     : rowItem.selected ? Theme.muted
                     : rowItem.isHovered ? Theme.alpha(Theme.muted, 0.5) : Theme.alpha(Theme.muted, 0)
                Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: 90 } }
            }
            // a file that has just arrived: a light that slowly goes out
            Rectangle {
                id: arrivalGlow
                anchors.fill: parent
                color: root.side === "remote" ? Theme.upload : Theme.download
                opacity: 0
                NumberAnimation on opacity {
                    id: glow
                    running: false
                    from: 0.22
                    to: 0
                    duration: 1600
                    easing.type: Easing.OutCubic
                }
            }
            onFreshChanged: if (fresh && !Theme.reducedMotion) glow.restart()
            Component.onCompleted: if (fresh && !Theme.reducedMotion) glow.restart()

            Rectangle {
                visible: root.pane.currentRow === rowItem.index && list.activeFocus
                width: 2
                height: parent.height
                color: Theme.ring
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.alpha(Theme.border, 0.06) }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.sp(4)
                anchors.rightMargin: Theme.sp(4)
                spacing: 14
                opacity: rowItem.isHidden ? 0.55 : 1

                FileTile {
                    Layout.rightMargin: -4
                    category: rowItem.category
                    open: rowItem.isDrop
                    scale: rowItem.isDrop ? 1.12 : 1
                    Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutBack } }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Label {
                        Layout.fillWidth: true
                        text: rowItem.name
                        font.weight: rowItem.kind === "dir" ? Font.Medium : Font.Normal
                        elide: Text.ElideMiddle
                    }
                    // what the comparison found
                    Label {
                        visible: text !== ""
                        text: ({ only: qsTr("only here"), newer: qsTr("newer"), older: qsTr("older"), differs: qsTr("differs") })[rowItem.mark] ?? ""
                        color: ({ only: Theme.info, newer: Theme.success, older: Theme.textDim, differs: Theme.warn })[rowItem.mark] ?? Theme.textDim
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
                Cell { key: "size"; text: rowItem.kind === "file" ? Format.size(rowItem.size) : ""; font.family: Theme.fontMono; horizontalAlignment: Text.AlignRight }
                Cell { key: "modified"; text: rowItem.modified >= 0 ? Format.date(rowItem.modified) : "" }
                Cell { key: "perms"; text: rowItem.perms; font.family: Theme.fontMono }
                Cell { key: "type"; text: Format.type(rowItem.name, rowItem.kind) }
                Cell { key: "owner"; text: rowItem.owner }
            }
        }

        property string typed: ""
        Timer { id: typedReset; interval: 900; onTriggered: list.typed = "" }
        function typeAhead(text) {
            typed += text
            typedReset.restart()
            let row = root.pane.rowForPrefix(typed, Math.max(0, root.pane.currentRow))
            if (row < 0 && typed.length > 1) {
                typed = text
                row = root.pane.rowForPrefix(typed, root.pane.currentRow + 1)
            }
            if (row >= 0) {
                root.pane.select(row, FilePane.One)
                root.reveal(row)
            }
        }
        function step(delta, range) {
            root.pane.moveCurrent(delta, range)
            root.reveal(root.pane.currentRow)
        }
        Keys.onPressed: event => {
            const shift = (event.modifiers & Qt.ShiftModifier) !== 0
            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
            const alt = (event.modifiers & Qt.AltModifier) !== 0
            const page = Math.max(1, Math.floor(height / root.rowHeight) - 1)
            if (alt || (ctrl && event.key !== Qt.Key_A)) {
                event.accepted = false
                return
            }
            switch (event.key) {
            case Qt.Key_Down: step(1, shift); break
            case Qt.Key_Up: step(-1, shift); break
            case Qt.Key_PageDown: step(page, shift); break
            case Qt.Key_PageUp: step(-page, shift); break
            case Qt.Key_Home: step(-1e6, shift); break
            case Qt.Key_End: step(1e6, shift); break
            case Qt.Key_A:
                if (ctrl) root.pane.selectAll()
                else typeAhead(event.text)
                break
            case Qt.Key_Space:
                if (root.pane.currentRow >= 0) root.pane.select(root.pane.currentRow, FilePane.Toggle)
                break
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (root.pane.currentRow >= 0) root.activated(root.pane.currentRow)
                break
            case Qt.Key_Backspace: root.pane.up(); break
            case Qt.Key_Menu: {
                const p = root.tilePoint(root.pane.currentRow)
                root.menuRequested(p ? root.mapFromItem(null, p.x, p.y) : Qt.point(40, 60))
                break
            }
            default:
                if (event.text.length === 1 && event.text > " ") { typeAhead(event.text); break }
                event.accepted = false
                return
            }
            event.accepted = true
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: list
        anchors.rightMargin: bar.size < 1 ? 10 : 0
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true
        property int row: -1
        property point start
        property bool deferred: false

        // the wheel moves the list under a resting pointer too
        function track() { row = containsMouse ? root.rowAt(mouseY + list.y) : -1 }
        Connections { target: list; function onContentYChanged() { mouse.track() } }

        onPressed: e => {
            list.forceActiveFocus()
            track()
            start = Qt.point(e.x, e.y)
            deferred = false
            if (row < 0) {
                if (!(e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)))
                    root.pane.clearSelection()
                return
            }
            if (e.button === Qt.RightButton) {
                if (!root.pane.isSelected(row))
                    root.pane.select(row, FilePane.One)
            } else if (e.modifiers & Qt.ControlModifier) {
                root.pane.select(row, FilePane.Toggle)
            } else if (e.modifiers & Qt.ShiftModifier) {
                root.pane.select(row, FilePane.Range)
            } else if (root.pane.isSelected(row)) {
                deferred = true // this may be the start of dragging the whole group
            } else {
                root.pane.select(row, FilePane.One)
            }
        }
        onPositionChanged: e => {
            if (!pressed || !(e.buttons & Qt.LeftButton)) {
                track()
                return
            }
            const at = mapToItem(null, e.x, e.y)
            if (root.dnd.active) {
                root.dnd.drag(at)
            } else if (root.pane.selectedCount > 0 && row >= 0 && !root.pane.atDrives
                       && Math.hypot(e.x - start.x, e.y - start.y) > 7) {
                deferred = false
                root.dnd.begin(root.side, root.pane.selectedItems(), at)
            }
        }
        onReleased: e => {
            if (root.dnd.active) {
                root.dnd.finish()
            } else if (deferred && row >= 0) {
                root.pane.select(row, FilePane.One)
            }
            deferred = false
            if (e.button === Qt.RightButton)
                root.menuRequested(mapToItem(root, e.x, e.y))
        }
        onCanceled: root.dnd.cancel()
        onDoubleClicked: e => {
            // the folder may open before the button is released: the new row under the pointer stays unselected
            deferred = false
            if (e.button === Qt.LeftButton && row >= 0)
                root.activated(row)
        }
        onExited: row = -1
    }
    MouseArea {
        anchors.fill: list
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: e => e.button === Qt.BackButton ? root.pane.back() : root.pane.forward()
    }

    TextField {
        id: editor
        property int row: -1
        visible: false
        z: 10
        x: Theme.sp(4) + 28
        y: list.y + row * root.rowHeight + list.originY - list.contentY + 3
        width: {
            let w = root.width - x - Theme.sp(3)
            for (const key in root.shown)
                w -= root.widths[key] + 14
            return Math.max(160, w)
        }
        height: 28
        leftPadding: 7
        rightPadding: 7
        color: Theme.text
        selectionColor: Theme.selection
        selectedTextColor: Theme.text
        font.family: Theme.fontText
        font.pixelSize: Theme.textSm
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            radius: Theme.radiusSmall
            color: Theme.popover
            border.width: 1
            border.color: Theme.ring
        }
        Accessible.name: qsTr("New name")
        function finish(commit) {
            if (!visible)
                return
            visible = false
            if (commit)
                root.pane.rename(row, text)
            list.forceActiveFocus()
        }
        Keys.onReturnPressed: finish(true)
        Keys.onEnterPressed: finish(true)
        Keys.onEscapePressed: finish(false)
        onActiveFocusChanged: if (!activeFocus) finish(true)
    }

    Column {
        anchors.centerIn: list
        spacing: Theme.sp(3)
        visible: root.pane.ready && root.pane.count === 0
        FileTile { anchors.horizontalCenter: parent.horizontalCenter; category: "dir"; side: 40; open: true }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.pane.filter !== "" ? qsTr("No names match “%1”").arg(root.pane.filter)
                : root.pane.totalCount > 0 ? (root.pane.hideSame && root.pane.compareMode !== "" ? qsTr("Nothing differs") : qsTr("Everything here is hidden by the filters")) : qsTr("This folder is empty")
            color: Theme.textDim
        }
    }
}
