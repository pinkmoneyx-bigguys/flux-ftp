import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Таблица файлов одной панели: заголовок с сортировкой, строки, выделение мышью и клавиатурой,
// правка имени на месте. Мышь ведёт одна область поверх списка: так перетаскивание не обрывается,
// когда список под ним обновляется.
Item {
    id: root

    required property FilePane pane
    required property string side
    required property DragLayer dnd
    readonly property alias list: list
    readonly property bool editing: editor.visible
    readonly property bool compact: width < 430
    readonly property int rowHeight: 36
    readonly property int hovered: mouse.containsMouse && !dnd.active ? mouse.row : -1
    // папка, над которой держат перетаскиваемые файлы
    readonly property int dropRow: (dnd.active && dnd.target && dnd.target.side === side) ? dnd.target.row : externalRow
    property int externalRow: -1

    signal activated(int row)
    signal menuRequested(point at)

    function rowAt(y) {
        const p = y - list.y + list.contentY - list.originY
        const r = Math.floor(p / rowHeight)
        return p >= 0 && r < list.count ? r : -1
    }
    // Середина плитки строки в координатах сцены; null, если строки не видно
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
        // нижнюю строку поднимаем над полоской действий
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
    // Список въезжает оттуда, куда мы идём: внутрь — справа, наружу — слева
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
            Text {
                text: hc.text
                color: hc.hovered || hc.sorted ? Theme.text : Theme.textFaint
                Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
                font.family: Theme.fontText
                font.pixelSize: 11
                font.weight: Font.Medium
                font.letterSpacing: 0.6
                font.capitalization: Font.AllUppercase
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
    }

    Rectangle {
        id: header
        width: parent.width
        height: 32
        color: Theme.light ? "#FAFAFA" : "#111111"
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.sp(4) + 34
            anchors.rightMargin: Theme.sp(4)
            spacing: 16
            HeadCell { text: "Имя"; key: "name"; Layout.fillWidth: true }
            HeadCell { text: "Размер"; key: "size"; alignRight: true; Layout.preferredWidth: 76 }
            HeadCell { visible: !root.compact; text: "Изменён"; key: "modified"; Layout.preferredWidth: 112 }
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
            // прерванное появление не должно оставить строку полупрозрачной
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
            // приехавший файл: подсветка, которая медленно гаснет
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
                spacing: 16
                opacity: rowItem.isHidden ? 0.55 : 1

                FileTile {
                    Layout.rightMargin: -6
                    category: rowItem.category
                    open: rowItem.isDrop
                    scale: rowItem.isDrop ? 1.12 : 1
                    Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutBack } }
                }
                Text {
                    Layout.fillWidth: true
                    text: rowItem.name
                    color: Theme.text
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textSm
                    font.weight: rowItem.kind === "dir" ? Font.Medium : Font.Normal
                    elide: Text.ElideMiddle
                }
                Text {
                    Layout.preferredWidth: 76
                    text: rowItem.kind === "file" ? Format.size(rowItem.size) : ""
                    color: Theme.textDim
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                Text {
                    visible: !root.compact
                    Layout.preferredWidth: 112
                    text: rowItem.modified >= 0 ? Format.date(rowItem.modified) : ""
                    color: Theme.textDim
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textXs
                    elide: Text.ElideRight
                }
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

        // колесо прокручивает список и под неподвижным курсором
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
                deferred = true // может, это начало перетаскивания всей группы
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
            } else if (Session.ready && root.pane.selectedCount > 0 && row >= 0 && !root.pane.atDrives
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
            // папка может открыться раньше, чем кнопку отпустят: новую строку под курсором не выделяем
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
        y: list.y + row * root.rowHeight + list.originY - list.contentY + 4
        width: Math.max(160, root.width - x - (root.compact ? 100 : 224))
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
        Accessible.name: "Новое имя"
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
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.pane.filter !== "" ? "Нет имён с «" + root.pane.filter + "»" : root.pane.totalCount > 0 ? "Здесь только скрытые файлы" : "Папка пуста"
            color: Theme.textDim
            font.family: Theme.fontText
            font.pixelSize: Theme.textSm
        }
    }
}
