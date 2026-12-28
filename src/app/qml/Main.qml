import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Окно Flux FTP: сверху действия, слева серверы и места на ПК, в карточке — две панели файлов,
// канал между ними и передачи.
FramelessWindow {
    id: window

    property string startArgument
    property bool sidebarCollapsed: UiSettings.layoutValue("sidebarCollapsed", false)
    // панель, которой достаются горячие клавиши
    property string focusSide: remoteView.table.list.activeFocus ? "remote" : localView.table.list.activeFocus ? "local" : _lastSide
    property string _lastSide: "local"
    readonly property PaneView focusView: focusSide === "remote" && Session.ready ? remoteView : localView
    readonly property bool dialogOpen: ask.visible || serverDialog.visible || settingsDialog.visible

    width: Math.round(Math.max(minimumWidth, Math.min(1240, Screen.width * 0.66)))
    height: Math.round(Math.max(minimumHeight, Math.min(780, (Screen.height - 48) * 0.72)))
    minimumWidth: 940
    minimumHeight: 600
    title: "Flux FTP"

    titleArea: titleBar
    minimizeButton: titleBar.minimizeButton
    maximizeButton: titleBar.maximizeButton
    closeButton: titleBar.closeButton
    hitTestItems: titleBar.interactiveItems

    Component.onCompleted: {
        x = Screen.virtualX + Math.round((Screen.width - width) / 2)
        y = Screen.virtualY + Math.max(0, Math.round((Screen.height - 48 - height) / 2))
        Session.local.showHidden = UiSettings.layoutValue("localHidden", false)
        Session.remote.showHidden = UiSettings.layoutValue("remoteHidden", true)
        sidebar.places = Core.places()
        Core.call("drives", {}, d => sidebar.drives = d ?? [])
        const downloads = sidebar.places.find(p => p.key === "downloads")
        Session.local.open(UiSettings.layoutValue("localPath", downloads ? downloads.path : ""))
        Session.loadSites(() => openArgument(startArgument))
    }
    onClosing: close => {
        if (Transfers.activeCount > 0 && !_leaving) {
            close.accepted = false
            Session.leaveAsked(Transfers.activeCount, yes => { if (yes) { _leaving = true; window.close() } })
        }
    }
    property bool _leaving: false

    // ссылка ftp:// из командной строки или из другой копии программы
    function openArgument(text) {
        if (!text || !/^ftps?:|^ftpes:/i.test(text))
            return
        if (Session.status === "off")
            connectView.fill(text)
        else
            Session.toast("Сначала отключитесь от «" + Session.siteName + "»", true)
    }
    function showTab(tab) {
        if (transfers.open && transfers.tab === tab) {
            transfers.open = false
        } else {
            transfers.tab = tab
            transfers.open = true
        }
    }
    function openRow(view, row) {
        const item = view.pane.itemAt(row)
        if (item.kind !== "file")
            view.pane.open(item.path)
        else if (Session.ready)
            view.send([item])
        else if (view.side === "local")
            Core.openPath(item.path)
    }
    function askDelete(view) {
        const items = view.pane.selectedItems()
        if (items.length === 0 || view.pane.atDrives)
            return
        // с ПК файлы уходят в корзину, а с сервера — навсегда
        if (view.side === "local") {
            view.pane.removeSelected()
            return
        }
        const folders = items.some(i => i.kind === "dir")
        ask.ask({
            title: items.length === 1 ? "Удалить «" + items[0].name + "» с сервера?" : "Удалить " + Format.objects(items.length) + " с сервера?",
            text: (folders ? "Папки удалятся вместе с содержимым. " : "") + "Вернуть файлы с сервера не получится.",
            lines: items.length > 1 ? items.map(i => i.name) : [],
            actions: [{ key: "delete", text: "Удалить", variant: "destructive" }]
        }, key => { if (key === "delete") view.pane.removeSelected(); view.focusList() })
    }

    Connections {
        target: Session.local
        function onPathChanged() { UiSettings.setLayoutValue("localPath", Session.local.path) }
    }
    Connections {
        target: Session
        function onToast(text, isError) { toast.show(text, isError) }
        function onStatusChanged() {
            if (Session.ready)
                remoteView.focusList()
            else if (Session.status === "off") {
                window._lastSide = "local"
                // без передач показывать нечего, а журнал ещё пригодится
                if (transfers.tab !== "log")
                    transfers.open = false
            }
        }
        function onLaunched(from, items) {
            if (!transfers.open) {
                transfers.tab = "list"
                transfers.open = true
            }
            const view = from === "local" ? localView : remoteView
            const to = channel.shore(from)
            let n = 0
            for (const item of items) {
                const at = view.table.tilePoint(view.pane.rowOf(item.name))
                if (!at || view.pane.childPath(item.name) !== item.path)
                    continue
                flights.fly(at, to, view.pane.itemAt(view.pane.rowOf(item.name)).category, n * 45, false)
                if (++n >= 6)
                    break
            }
            // отправленное больше не выделено: полоска действий не закрывает строки
            view.pane.clearSelection()
        }
        function onCertificateAsked(site, fingerprint, changed, password) {
            ask.ask({
                title: changed ? "Сертификат сервера изменился" : "Доверять этому серверу?",
                text: (changed ? "Раньше «" + Session.label(site) + "» показывал другой сертификат. Так бывает после его замены, но так же выглядит и перехват соединения. Сверьте отпечаток с владельцем сервера."
                               : "«" + Session.label(site) + "» шифрует соединение сертификатом, который никто не заверил. Для FTP это обычное дело. Если есть возможность, сверьте отпечаток с владельцем сервера.")
                      + "\n\nОтпечаток SHA-256:\n" + fingerprint.slice(0, 48) + "\n" + fingerprint.slice(48),
                actions: [{ key: "trust", text: changed ? "Доверять новому" : "Доверять", variant: changed ? "destructive" : "default" }]
            }, key => { if (key === "trust") Session.trust(site, fingerprint, password) })
        }
        function onConflictAsked(names, folders, side, answer) {
            const where = side === "remote" ? "на сервере" : "на компьютере"
            ask.ask({
                title: names.length === 1 ? "«" + names[0] + "» уже есть " + where : "Уже есть " + where + ": " + Format.objects(names.length),
                text: folders ? "Папки объединятся, а файлы с одинаковыми именами заменятся, если выбрать «Заменить»." : "",
                lines: names.length > 1 ? names : [],
                actions: [{ key: "skip", text: "Пропустить", variant: "outline" }, { key: "rename", text: "Оставить оба", variant: "outline" }, { key: "replace", text: "Заменить" }]
            }, answer)
        }
        function onLeaveAsked(active, answer) {
            ask.ask({
                title: "Прервать передачу?",
                text: active === 1 ? "Файлы ещё передаются. Незаконченное придётся отправить заново." : "Ещё идут передачи: " + active + ". Незаконченное придётся отправить заново.",
                cancel: "Продолжить передачу",
                actions: [{ key: "leave", text: "Прервать", variant: "destructive" }]
            }, key => answer(key === "leave"))
        }
    }
    Connections {
        target: Transfers
        function onSettled(batch) {
            if (batch.state === "failed" && !(transfers.open && transfers.tab === "list"))
                toast.show("Не удалось передать: " + batch.title, true)
        }
    }
    // приехавшие файлы вылетают из канала к своим строкам
    Connections { target: Session.remote; function onCountChanged() { window.land("remote") } }
    Connections { target: Session.local; function onCountChanged() { window.land("local") } }
    property var _landing: ({})
    function land(side) {
        const names = _landing[side]
        if (!names)
            return
        delete _landing[side]
        const view = side === "local" ? localView : remoteView
        const from = channel.shore(side)
        let n = 0
        for (const name of names) {
            const row = view.pane.rowOf(name)
            const at = view.table.tilePoint(row)
            if (at)
                flights.fly(from, at, view.pane.itemAt(row).category, n * 45, true)
            if (++n >= 6)
                break
        }
    }
    Connections {
        target: channel.upLane
        function onArrived(batches) { window._landing.remote = batches[0].landed }
    }
    Connections {
        target: channel.downLane
        function onArrived(batches) { window._landing.local = batches[0].landed }
    }

    // --- Горячие клавиши -------------------------------------------------------------------------
    component Key: Shortcut { enabled: !window.dialogOpen }
    Key { sequence: "F5"; onActivated: window.focusView.pane.refresh() }
    Key { sequence: "F2"; onActivated: window.focusView.rename() }
    Key { sequence: "F7"; onActivated: window.focusView.newFolder() }
    Key { sequence: "Delete"; enabled: !window.dialogOpen && window.focusView.table.list.activeFocus; onActivated: window.askDelete(window.focusView) }
    Key { sequence: "Ctrl+Return"; onActivated: window.focusView.send() }
    Key { sequence: "Alt+Left"; onActivated: window.focusView.pane.back() }
    Key { sequence: "Alt+Right"; onActivated: window.focusView.pane.forward() }
    Key { sequence: "Alt+Up"; onActivated: window.focusView.pane.up() }
    Key { sequence: "Ctrl+L"; onActivated: window.focusView.editPath() }
    Key { sequence: "Ctrl+F"; onActivated: window.focusView.openFilter() }
    Key { sequence: "Ctrl+N"; onActivated: serverDialog.edit(null) }
    Key { sequence: "Ctrl+J"; onActivated: window.showTab("log") }
    Key { sequence: "Ctrl+B"; onActivated: window.toggleSidebar() }
    Key { sequence: "Tab"; enabled: !window.dialogOpen && Session.ready && window.focusView.table.list.activeFocus; onActivated: (window.focusSide === "local" ? remoteView : localView).focusList() }
    Key { sequence: "Escape"; enabled: dnd.active; onActivated: dnd.cancel() }

    function toggleSidebar() {
        sidebarCollapsed = !sidebarCollapsed
        UiSettings.setLayoutValue("sidebarCollapsed", sidebarCollapsed)
    }

    // --- Раскладка -------------------------------------------------------------------------------
    TitleBar {
        id: titleBar
        width: parent.width
        collapsed: window.sidebarCollapsed
        railWidth: sidebar.railWidth
        logOpen: transfers.open && transfers.tab === "log"
        onSidebarToggleRequested: window.toggleSidebar()
        onNewServerRequested: serverDialog.edit(null)
        onLogRequested: window.showTab("log")
    }
    Sidebar {
        id: sidebar
        anchors.top: titleBar.bottom
        anchors.bottom: parent.bottom
        width: implicitWidth
        collapsed: window.sidebarCollapsed
        onNewServerRequested: serverDialog.edit(null)
        onEditRequested: site => serverDialog.edit(site)
        onSettingsRequested: settingsDialog.open()
    }

    Surface {
        id: card
        kind: "inset"
        anchors.top: titleBar.bottom
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: Theme.sp(2)
        anchors.bottomMargin: Theme.sp(2)

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Item {
                id: panes
                Layout.fillWidth: true
                Layout.fillHeight: true
                property real split: UiSettings.layoutValue("split", 0.5)
                readonly property real leftWidth: Math.round(Math.max(300, Math.min(width - 300, width * split)))

                PaneView {
                    id: localView
                    objectName: "localView"
                    side: "local"
                    dnd: dnd
                    width: panes.leftWidth
                    height: parent.height
                    onDeleteRequested: window.askDelete(localView)
                    onOpenRequested: row => window.openRow(localView, row)
                    table.list.onActiveFocusChanged: if (table.list.activeFocus) window._lastSide = "local"
                }
                Rectangle { x: panes.leftWidth; width: 1; height: parent.height; color: Theme.border }

                Item {
                    x: panes.leftWidth + 1
                    width: parent.width - x
                    height: parent.height
                    ConnectView {
                        id: connectView
                        anchors.fill: parent
                        opacity: Session.ready ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed } }
                    }
                    PaneView {
                        id: remoteView
                        objectName: "remoteView"
                        side: "remote"
                        dnd: dnd
                        anchors.fill: parent
                        opacity: Session.ready ? 1 : 0
                        visible: opacity > 0
                        enabled: Session.ready
                        transform: Translate {
                            y: Session.ready || Theme.reducedMotion ? 0 : 14
                            Behavior on y { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
                        }
                        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed } }
                        onDeleteRequested: window.askDelete(remoteView)
                        onOpenRequested: row => window.openRow(remoteView, row)
                        table.list.onActiveFocusChanged: if (table.list.activeFocus) window._lastSide = "remote"
                    }
                }
                MouseArea {
                    x: panes.leftWidth - 3
                    width: 7
                    height: parent.height
                    cursorShape: Qt.SplitHCursor
                    preventStealing: true
                    onPositionChanged: e => { if (pressed) panes.split = Math.max(0.2, Math.min(0.8, mapToItem(panes, e.x, 0).x / panes.width)) }
                    onReleased: UiSettings.setLayoutValue("split", panes.split)
                    onDoubleClicked: { panes.split = 0.5; UiSettings.setLayoutValue("split", 0.5) }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Session.ready ? channel.implicitHeight : 0
                visible: Layout.preferredHeight > 0.5
                clip: Layout.preferredHeight < channel.implicitHeight
                Behavior on Layout.preferredHeight { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve } }
                Channel { id: channel; width: parent.width; height: implicitHeight }
            }
            TransferPane {
                id: transfers
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                maxHeight: Math.max(130, card.height - 60 - 220)
                onCloseRequested: open = false
                onErrorsRequested: batch => ask.ask({ title: "Не передано: " + Format.files(batch.errorCount), lines: batch.errors, cancel: "Закрыть",
                    actions: batch.canRetry ? [{ key: "retry", text: "Повторить" }] : [] }, key => { if (key === "retry") Core.call("batch_retry", { id: batch.id }) })
            }
        }
    }

    // --- Поверх окна -----------------------------------------------------------------------------
    FlightLayer { id: flights; anchors.fill: parent; z: 50 }
    DragLayer {
        id: dnd
        anchors.fill: parent
        z: 60
        probe: (at, from) => {
            const view = from === "local" ? remoteView : localView
            if (!view.canDrop || !view.visible)
                return null
            const p = view.mapFromItem(null, at.x, at.y)
            if (p.x < 0 || p.y < 0 || p.x > view.width || p.y > view.height)
                return null
            const row = view.table.rowAt(view.table.mapFromItem(null, at.x, at.y).y)
            return { side: view.side, row: row >= 0 && view.pane.itemAt(row).kind === "dir" ? row : -1 }
        }
        onDropped: (items, from, target) => {
            const view = target.side === "local" ? localView : remoteView
            Session.send(from, items, target.row >= 0 ? view.pane.itemAt(target.row).path : view.pane.path)
        }
    }
    UiToast { id: toast; parent: card; anchors.margins: Theme.sp(4) }
    AskDialog { id: ask }
    ServerDialog {
        id: serverDialog
        onDeleteRequested: site => ask.ask({
            title: "Удалить «" + Session.label(site) + "» из списка?",
            text: "Сохранённый пароль тоже удалится. Файлы на сервере останутся.",
            actions: [{ key: "delete", text: "Удалить", variant: "destructive" }]
        }, key => { if (key === "delete") Session.deleteSite(site.id) })
    }
    SettingsDialog { id: settingsDialog }
}
