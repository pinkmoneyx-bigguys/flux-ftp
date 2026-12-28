import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Панель файлов целиком: строка пути с кнопками, фильтр, таблица, сообщение об ошибке и плавающая
// полоска действий с выделенным.
Item {
    id: root

    required property string side
    required property DragLayer dnd
    readonly property FilePane pane: Session.pane(side)
    readonly property alias table: table
    readonly property bool dropHere: (dnd.active && dnd.target !== null && dnd.target.side === side) || external.containsDrag
    readonly property bool canDrop: pane.ready && !pane.atDrives

    signal deleteRequested()
    signal openRequested(int row)

    function send(items) { Session.send(side, items ?? pane.selectedItems()) }
    function focusList() { table.list.forceActiveFocus() }
    function editPath() { crumbs.edit() }
    function openFilter() { filterBar.open = true; filterInput.field.forceActiveFocus() }
    function newFolder() { pane.createFolder() }
    function rename() { table.beginRename(pane.currentRow) }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 48

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.sp(2.5)
                anchors.rightMargin: Theme.sp(2.5)
                spacing: 2
                ToolIcon { objectName: root.side + "Back"; text: "Назад"; tip: "Назад (Alt+←)"; iconPath: Icons.back; enabled: root.pane.canGoBack; onClicked: root.pane.back() }
                ToolIcon { objectName: root.side + "Up"; text: "На уровень выше"; tip: "На уровень выше (Backspace)"; iconPath: Icons.up; enabled: root.pane.canGoUp; onClicked: root.pane.up() }
                Crumbs {
                    id: crumbs
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    pane: root.pane
                    rootIcon: root.side === "local" ? Icons.monitor : Icons.server
                    rootName: root.side === "local" ? "Этот компьютер" : Session.siteName
                    onDone: root.focusList()
                }
                ToolIcon { text: "Фильтр"; tip: "Фильтр по имени (Ctrl+F)"; iconPath: Icons.search; checked: filterBar.open; onClicked: filterBar.open ? filterBar.close() : root.openFilter() }
                ToolIcon { objectName: root.side + "NewFolder"; text: "Новая папка"; tip: "Новая папка (F7)"; iconPath: Icons.folderPlus; enabled: root.canDrop; onClicked: root.newFolder() }
                ToolIcon {
                    id: refreshButton
                    text: "Обновить"
                    tip: "Обновить (F5)"
                    iconPath: Icons.refresh
                    onClicked: { root.pane.refresh(); if (!Theme.reducedMotion) spin.restart() }
                    RotationAnimation on rotation { id: spin; running: false; from: 0; to: 360; duration: 600; easing.type: Easing.OutCubic }
                }
            }
            // загрузка: короткий огонёк бежит по нижней границе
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
            // быстрые ответы не мигают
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
            id: filterBar
            property bool open: false
            function close() { open = false; root.pane.filter = ""; root.focusList() }
            Layout.fillWidth: true
            Layout.preferredHeight: open ? 48 : 0
            clip: true
            visible: Layout.preferredHeight > 0.5
            Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
            UiInput {
                id: filterInput
                x: Theme.sp(3)
                y: 8
                width: parent.width - Theme.sp(6)
                iconPath: Icons.search
                placeholderText: "Показать имена, в которых есть…"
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

        // Что пошло не так — и кнопка закрыть
        Rectangle {
            id: notice
            property string text: ""
            readonly property bool open: root.pane.notice !== ""
            Connections { target: root.pane; function onNoticeChanged() { if (root.pane.notice !== "") notice.text = root.pane.notice } }
            Layout.fillWidth: true
            Layout.preferredHeight: open ? 40 : 0
            visible: Layout.preferredHeight > 0.5
            clip: true
            color: Theme.alpha(Theme.error, 0.1)
            Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
            RowLayout {
                width: parent.width - Theme.sp(6)
                x: Theme.sp(4)
                height: 40
                spacing: 8
                Icon { path: Icons.alert; size: 15; strokeWidth: 1.9; color: Theme.error }
                Text { Layout.fillWidth: true; text: notice.text; color: Theme.text; font.family: Theme.fontText; font.pixelSize: Theme.textSm; elide: Text.ElideRight }
                ToolIcon { text: "Закрыть"; iconPath: Icons.x; iconSize: 13; onClicked: root.pane.notice = "" }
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

    // Контур панели, когда файлы можно бросить в открытую папку
    Rectangle {
        anchors.fill: parent
        anchors.margins: 5
        radius: Theme.radiusCtl
        color: Theme.alpha(root.side === "remote" ? Theme.upload : Theme.download, 0.05)
        border.width: 1.5
        border.color: Theme.alpha(root.side === "remote" ? Theme.upload : Theme.download, 0.7)
        opacity: root.dropHere && table.dropRow < 0 ? 1 : 0
        scale: opacity > 0 || Theme.reducedMotion ? 1 : 0.99
        visible: opacity > 0
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
    }

    // Файлы из Проводника — на сервер
    DropArea {
        id: external
        property int row: -1
        anchors.fill: parent
        enabled: root.side === "remote" && Session.ready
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
            Core.call("local_inspect", { paths: Core.localPaths(drop.urls) }, items => {
                if (items && items.length > 0)
                    Session.send("local", items, dest)
            })
        }
    }

    // --- Действия с выделенным: полоска всплывает снизу ------------------------------------------
    Item {
        id: actions
        readonly property bool open: root.pane.selectedCount > 0 && !root.pane.atDrives && !root.dnd.active && !table.editing
        // пока полоска прячется, числа на ней остаются прежними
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
        // справа: имя строки под полоской остаётся видно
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
                Text {
                    Layout.rightMargin: 8
                    text: Format.objects(actions.count) + (actions.bytes > 0 ? "  " + Format.size(actions.bytes) : "")
                    color: Theme.textDim
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textSm
                }
                ToolIcon { objectName: root.side + "Rename"; placement: "top"; text: "Переименовать"; tip: "Переименовать (F2)"; iconPath: Icons.pencil; enabled: actions.count === 1; onClicked: root.rename() }
                ToolIcon { objectName: root.side + "Delete"; placement: "top"; text: "Удалить"; tip: root.side === "local" ? "В корзину (Del)" : "Удалить с сервера (Del)"; iconPath: Icons.trash; onClicked: root.deleteRequested() }
                UiButton {
                    objectName: root.side + "Send"
                    visible: Session.ready
                    Layout.leftMargin: 4
                    focusPolicy: Qt.NoFocus
                    iconPath: root.side === "local" ? Icons.upload : Icons.download
                    text: root.side === "local" ? "Отправить" : "Скачать"
                    onClicked: root.send()
                }
            }
        }
    }

    UiMenu {
        id: menu
        implicitWidth: 248
        readonly property bool any: root.pane.selectedCount > 0
        readonly property var current: visible ? root.pane.itemAt(root.pane.currentRow) : ({})
        UiMenuItem { text: "Открыть"; iconPath: Icons.folderOpen; shortcut: "Enter"; enabled: menu.any && (menu.current.kind !== "file" || root.side === "local"); onTriggered: menu.current.kind === "file" ? Core.openPath(menu.current.path) : root.openRequested(root.pane.currentRow) }
        UiMenuItem { text: root.side === "local" ? "Отправить на сервер" : "Скачать"; iconPath: root.side === "local" ? Icons.upload : Icons.download; shortcut: "Ctrl+Enter"; enabled: menu.any && Session.ready && !root.pane.atDrives; onTriggered: root.send() }
        UiMenuItem { text: root.side === "local" ? "Показать в Проводнике" : "Копировать путь"; iconPath: root.side === "local" ? Icons.open : Icons.copy; enabled: menu.any; onTriggered: root.side === "local" ? Core.reveal(menu.current.path) : Core.copyText(menu.current.path) }
        UiMenuSeparator {}
        UiMenuItem { text: "Новая папка"; iconPath: Icons.folderPlus; shortcut: "F7"; enabled: root.canDrop; onTriggered: root.newFolder() }
        UiMenuItem { text: "Переименовать"; iconPath: Icons.pencil; shortcut: "F2"; enabled: root.pane.selectedCount === 1 && !root.pane.atDrives; onTriggered: root.rename() }
        UiMenuItem { text: root.side === "local" ? "В корзину" : "Удалить"; iconPath: Icons.trash; shortcut: "Del"; destructive: true; enabled: menu.any && !root.pane.atDrives; onTriggered: root.deleteRequested() }
        UiMenuSeparator {}
        UiMenuItem {
            text: root.pane.showHidden ? "Скрыть скрытые файлы" : "Показать скрытые файлы"
            iconPath: Icons.view
            onTriggered: { root.pane.showHidden = !root.pane.showHidden; UiSettings.setLayoutValue(root.side + "Hidden", root.pane.showHidden) }
        }
    }
}
