import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// The window of Flux FTP: tabs and tools on top, servers and places on the left, and in the card the two file
// panes, the channel between them and the queue.
FramelessWindow {
    id: window

    property string startArgument
    // the test bench: nothing goes out to the internet on its own
    property bool quiet: false
    property bool sidebarCollapsed: UiSettings.layoutValue("sidebarCollapsed", false)
    // the pane that gets the shortcuts
    property string focusSide: remoteView.table.list.activeFocus ? "remote" : localView.table.list.activeFocus ? "local" : _lastSide
    property string _lastSide: "local"
    readonly property PaneView focusView: focusSide === "remote" && Session.ready ? remoteView : localView
    readonly property bool dialogOpen: ask.visible || serverDialog.visible || settingsDialog.visible || merge.visible || rights.visible || search.visible || after.visible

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
        Options.apply()
        sidebar.places = Desktop.places()
        Core.call("drives", {}, d => sidebar.drives = d ?? [])
        const downloads = sidebar.places.find(p => p.key === "downloads")
        Session.local.open(UiSettings.layoutValue("localPath", downloads ? downloads.path : ""))
        Session.loadSites(() => openArgument(startArgument))
        if (!quiet)
            Updater.checkAtStart()
    }
    property bool _leaving: false
    onClosing: close => {
        if (Transfers.movingCount === 0 || _leaving)
            return
        close.accepted = false
        ask.ask({
            title: qsTr("Quit while files are being transferred?"),
            text: qsTr("The queue is kept. Next time you can go on from the same place."),
            cancel: qsTr("Stay"),
            actions: [{ key: "leave", text: qsTr("Quit") }]
        }, key => { if (key === "leave") window.quit(); else Updater.installOnQuit(false) })
    }
    function quit() {
        _leaving = true
        close()
    }

    // a link from the command line or from another copy of the program
    function openArgument(text) {
        if (!text || !/^(ftps?|ftpes|sftp):/i.test(text))
            return
        if (Session.status !== "off")
            Session.newTab()
        connectView.fill(text)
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
        const how = Options.values.doubleClick
        if (item.kind === "dir" || item.kind === "drive")
            view.pane.open(item.path)
        else if (how === "edit" || (view.side === "local" && !Session.ready))
            view.edit()
        else
            view.send([item], how === "queue" ? { hold: true } : undefined)
    }
    function askDelete(view) {
        const items = view.pane.selectedItems()
        if (items.length === 0 || view.pane.atDrives)
            return
        // here they go to the recycle bin, on a server they are gone for good
        if (view.side === "local") {
            view.pane.removeSelected()
            return
        }
        const folders = items.some(i => i.kind === "dir")
        ask.ask({
            title: items.length === 1 ? qsTr("Delete “%1” from the server?").arg(items[0].name) : qsTr("Delete %1 from the server?").arg(Format.objects(items.length)),
            text: (folders ? qsTr("Folders are deleted with everything in them.") + " " : "") + qsTr("This cannot be undone."),
            lines: items.length > 1 ? items.map(i => i.name) : [],
            actions: [{ key: "delete", text: qsTr("Delete"), variant: "destructive" }]
        }, key => { if (key === "delete") view.pane.removeSelected(); view.focusList() })
    }
    function deleteServer(site) {
        ask.ask({
            title: qsTr("Remove “%1” from the list?").arg(Session.label(site)),
            text: qsTr("The saved password is removed too. The files on the server stay."),
            actions: [{ key: "delete", text: qsTr("Remove"), variant: "destructive" }]
        }, key => { if (key === "delete") Session.deleteSite(site.id) })
    }
    function bookmark() {
        const site = Session.site
        ask.ask({
            title: qsTr("Bookmark these folders"), lines: [Session.local.path, Session.remote.path].filter(p => p !== ""),
            fields: [{ label: qsTr("Name"), text: Session.remote.path.split("/").pop() || "/" }], actions: [{ key: "save", text: qsTr("Save") }]
        }, (key, values) => {
            if (key === "save" && values[0].trim() !== "")
                Session.saveSite(Object.assign({}, site, { bookmarks: site.bookmarks.concat([{ name: values[0].trim(), local: Session.local.path, remote: Session.remote.path }]) }), null)
        })
    }

    // --- FileZilla -------------------------------------------------------------------------------
    readonly property string _xml: qsTr("FileZilla server list") + "|*.xml"
    function importFrom(path) {
        Core.call("filezilla_import", { path }, (r, err) => {
            if (err)
                return Session.toast(err.message, true)
            Session.loadSites()
            const some = r.added === 0 ? qsTr("All these servers are already in the list") : qsTr("Servers added: %1").arg(r.added)
            Session.toast(r.locked > 0 ? some + ". " + qsTr("%n password(s) are locked with a master password and have to be typed in", "", r.locked) : some, false)
        })
    }
    function askImport() {
        Core.call("filezilla_find", {}, own => {
            if (!own)
                return pickImport()
            ask.ask({ title: qsTr("Import servers from FileZilla?"), text: qsTr("FileZilla is set up on this computer. Its servers will be added to the list, those already there are left alone."),
                actions: [{ key: "file", text: qsTr("Another file…"), variant: "outline" }, { key: "own", text: qsTr("Import") }] }, key => {
                if (key === "own")
                    importFrom(own)
                else if (key === "file")
                    pickImport()
            })
        })
    }
    function pickImport() {
        const f = Desktop.pickFile(window, qsTr("Choose the server list"), _xml)
        if (f !== "")
            importFrom(f)
    }
    function askExport() {
        ask.ask({ title: qsTr("Export the servers for FileZilla"), text: qsTr("Passwords in the file can be read by anyone who gets it."),
            actions: [{ key: "with", text: qsTr("With passwords"), variant: "outline" }, { key: "without", text: qsTr("Without passwords") }] }, key => {
            if (key === "")
                return
            const f = Desktop.pickSaveFile(window, qsTr("Export the servers for FileZilla"), _xml, "Flux FTP.xml")
            if (f !== "")
                Core.call("filezilla_export", { path: f, passwords: key === "with" }, (r, err) => Session.toast(err ? err.message : qsTr("Servers exported"), Boolean(err)))
        })
    }

    // --- Files opened from servers ---------------------------------------------------------------
    // "site path" of the copies that went back and have to be marked as sent when they arrive
    property var _returning: ({})
    function sendBack(copy, force) {
        Core.call("edit_send", { id: copy.id, force }, (r, err) => {
            if (!err) {
                _returning[copy.site + " " + copy.remote] = true
            } else if (err.kind === "changed") {
                ask.ask({
                    title: qsTr("“%1” has changed on the server").arg(copy.name),
                    text: qsTr("Someone has changed the file since you opened it. Uploading replaces their version with yours."),
                    actions: [{ key: "force", text: qsTr("Replace"), variant: "destructive" }]
                }, key => { if (key === "force") sendBack(copy, true) })
            } else {
                Session.toast(err.message, true)
            }
        })
    }
    property var _askedEdits: ({})
    Connections {
        target: Core
        function onEdited(copy) {
            if (Options.values.editUpload === "always")
                return window.sendBack(copy, false)
            // saved again while the question is still open: one question is enough
            if (window._askedEdits[copy.id])
                return
            window._askedEdits[copy.id] = true
            ask.ask({
                title: qsTr("Upload “%1”?").arg(copy.name), text: qsTr("You have saved the file. The new version goes back to the server, to %1").arg(copy.remote),
                cancel: qsTr("Not now"), actions: [{ key: "send", text: qsTr("Upload"), safe: true }]
            }, key => { delete window._askedEdits[copy.id]; if (key === "send") window.sendBack(copy, false) })
        }
        function onQuestion(q) {
            ask.ask({
                title: q.title || qsTr("The server asks"), text: q.text, fields: q.prompts.map(p => ({ label: p.text, secret: !p.shown })),
                actions: [{ key: "ok", text: qsTr("Continue") }]
            }, (key, values) => Core.call("answers", { id: q.id, answers: key === "ok" ? values : null }))
        }
    }

    Connections {
        target: Session.local
        function onPathChanged() { if (Session.local.ready) UiSettings.setLayoutValue("localPath", Session.local.path) }
    }
    Connections {
        target: Session
        function onToast(text, isError) { toast.show(text, isError) }
        function onStatusChanged() {
            if (Session.ready)
                remoteView.focusList()
            else if (Session.status === "off")
                window._lastSide = "local"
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
                flights.fly(at, to, view.pane.itemAt(view.pane.rowOf(item.name)).category, n * 45)
                if (++n >= 6)
                    break
            }
            // what has been sent is no longer selected: the action bar does not cover the rows
            view.pane.clearSelection()
        }
        function onTrustAsked(tab, site, kind, fingerprint, password) {
            const name = Session.label(site)
            const changed = kind === "cert-changed" || kind === "hostkey-changed"
            const plain = kind === "insecure" || kind === "downgrade"
            const texts = {
                "cert": [qsTr("Trust this server?"), qsTr("“%1” encrypts the connection with a certificate that no authority has signed. That is common for FTP. If you can, compare the fingerprint with the owner of the server.").arg(name)],
                "cert-changed": [qsTr("The certificate of the server has changed"), qsTr("“%1” used to show another certificate. It may have been renewed, but an intercepted connection looks the same. Compare the fingerprint with the owner of the server.").arg(name)],
                "hostkey": [qsTr("Trust this server?"), qsTr("This is the first connection to “%1”. If you can, compare the fingerprint of its key with the owner of the server.").arg(name)],
                "hostkey-changed": [qsTr("The key of the server has changed"), qsTr("“%1” used to have another key. The server may have been set up anew, but an intercepted connection looks the same. Compare the fingerprint with the owner of the server.").arg(name)],
                "insecure": [qsTr("Send the password without encryption?"), qsTr("“%1” does not encrypt the connection. Anyone on the way can read the password and the files. In your own network that may be fine.").arg(name)],
                "downgrade": [qsTr("The connection is no longer encrypted"), qsTr("“%1” used to encrypt the connection and now does not. Its settings may have changed, but an attack looks the same. Sending the password would let others read it.").arg(name)]
            }[kind]
            // SHA-256 in hexadecimal takes two lines
            const print = fingerprint.length > 64 ? fingerprint.slice(0, 48) + "\n" + fingerprint.slice(48) : fingerprint
            ask.ask({
                title: texts[0], text: texts[1] + (print !== "" ? "\n\n" + qsTr("Fingerprint SHA-256:") + "\n" + print : ""),
                actions: [{ key: "trust", text: plain ? qsTr("Connect anyway") : changed ? qsTr("Trust the new one") : qsTr("Trust"), variant: changed || plain ? "destructive" : "default" }]
            }, key => { if (key === "trust") Session.trust(tab, site, kind, fingerprint, password) })
        }
    }
    Connections {
        target: Transfers
        function onProgressed(batch) { Session.show(batch) }
        function onSettled(batch) {
            if (batch.state === "failed" && !(transfers.open && transfers.tab === "list"))
                toast.show(qsTr("Not transferred: %1").arg(batch.name), true)
            // batches of the server in front ride the channel to the end first
            if (batch.site !== Transfers.site || batch.state !== "done")
                Session.show(batch)
            for (const name of batch.landed) {
                const path = batch.dest + (batch.dest.endsWith("/") ? "" : "/") + name, key = batch.site + " " + path
                if (batch.direction === "upload" && batch.state === "done" && window._returning[key]) {
                    delete window._returning[key]
                    Core.call("edit_sent", { site: batch.site, path })
                }
            }
        }
        function onAllDone(failed) {
            Desktop.callAttention(window)
            // with errors left the computer stays on, so that they are not missed
            if (Options.afterQueue !== "" && !failed)
                after.start(Options.afterQueue)
        }
        function onChanged() { taskbar.restart() }
    }
    Timer {
        id: taskbar
        interval: 250
        onTriggered: {
            const t = Transfers.total
            Desktop.setProgress(window, Transfers.activeCount === 0 ? "" : Transfers.paused ? "paused" : t.active === 0 ? "" : t.scanning && t.progress === 0 ? "busy" : "normal", t.progress)
            if (!window._queueSeen && Transfers.count > 0) {
                window._queueSeen = true
                if (!transfers.open) {
                    transfers.tab = "list"
                    transfers.open = true
                }
            }
        }
    }
    property bool _queueSeen: false
    // files that have arrived fly out of the channel to their rows
    Connections { target: Session.remote; function onListed() { window.land("remote"); window.pick("remote") } }
    Connections { target: Session.local; function onListed() { window.land("local"); window.pick("local") } }
    // the file a search led to: selected once its folder is open
    property var _wanted: null
    function pick(side) {
        const w = _wanted
        const view = side === "local" ? localView : remoteView
        if (!w || w.side !== side || view.pane.path !== w.dir)
            return
        const row = view.pane.rowOf(w.name)
        if (row < 0)
            return
        _wanted = null
        view.pane.select(row, FilePane.One)
        view.table.list.positionViewAtIndex(row, ListView.Center)
        view.focusList()
    }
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
                flights.fly(from, at, view.pane.itemAt(row).category, n * 45, view.table.list)
            if (++n >= 6)
                break
        }
    }
    Connections {
        target: channel.upLane
        function onArrived(batches) { window._landing.remote = batches[0].landed; batches.forEach(b => Session.show(b)) }
    }
    Connections {
        target: channel.downLane
        function onArrived(batches) { window._landing.local = batches[0].landed; batches.forEach(b => Session.show(b)) }
    }

    // --- Shortcuts -------------------------------------------------------------------------------
    component Key: Shortcut { enabled: !window.dialogOpen }
    Key { sequence: "F5"; onActivated: window.focusView.pane.refresh() }
    Key { sequence: "F2"; onActivated: window.focusView.rename() }
    Key { sequence: "F7"; onActivated: window.focusView.pane.createFolder() }
    Key { sequence: "Shift+F7"; onActivated: window.focusView.pane.createFile() }
    Key { sequence: "F3"; onActivated: search.begin(window.focusSide) }
    Key { sequence: "F4"; onActivated: window.focusView.edit() }
    Key { sequence: "Ctrl+I"; onActivated: window.focusView.pane.invertSelection() }
    Key { sequence: "Ctrl+T"; onActivated: Session.newTab() }
    Key { sequence: "Ctrl+W"; onActivated: Session.closeTab(Session.index) }
    Key { sequence: "Ctrl+Tab"; onActivated: Session.step(1) }
    Key { sequence: "Ctrl+Shift+Tab"; onActivated: Session.step(-1) }
    Key { sequence: "Ctrl+,"; onActivated: settingsDialog.show() }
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

    // --- Layout ----------------------------------------------------------------------------------
    TitleBar {
        id: titleBar
        width: parent.width
        collapsed: window.sidebarCollapsed
        railWidth: sidebar.railWidth
        tabsLeft: sidebar.width
        logOpen: transfers.open && transfers.tab === "log"
        onSidebarToggleRequested: window.toggleSidebar()
        onLogRequested: window.showTab("log")
        onSearchRequested: search.begin(window.focusSide)
        onFiltersRequested: settingsDialog.show("filters")
    }
    Sidebar {
        id: sidebar
        anchors.top: titleBar.bottom
        anchors.bottom: parent.bottom
        width: implicitWidth
        collapsed: window.sidebarCollapsed
        onNewServerRequested: serverDialog.edit(null)
        onEditRequested: site => serverDialog.edit(site)
        onDeleteRequested: site => window.deleteServer(site)
        onImportRequested: window.askImport()
        onExportRequested: window.askExport()
        onSettingsRequested: settingsDialog.show()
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
                        onImportRequested: path => window.importFrom(path)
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
                        onRightsRequested: rights.edit(Session.remote)
                        onBookmarkRequested: window.bookmark()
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
            }
        }
    }

    // --- Over the window -------------------------------------------------------------------------
    FlightLayer { id: flights; anchors.fill: parent; z: 50 }
    DragLayer {
        id: dnd
        anchors.fill: parent
        z: 60
        probe: (at, from) => {
            for (const view of [localView, remoteView]) {
                if (!view.pane.ready || !view.visible)
                    continue
                const p = view.mapFromItem(null, at.x, at.y)
                if (p.x < 0 || p.y < 0 || p.x > view.width || p.y > view.height)
                    continue
                const t = view.targetAt(at)
                if (!t || (view.side !== from && !Session.ready))
                    return null
                // within a side files are moved: not into the folder they are in, nor into themselves
                if (view.side === from && (t.path === view.pane.path || dnd.items.some(i => i.path === t.path || t.path.startsWith(i.path + (from === "local" ? "\\" : "/")))))
                    return null
                return t
            }
            return null
        }
        onDropped: (items, from, target) => {
            if (target.side === from)
                Session.pane(from).moveInto(items, target.path)
            else
                Session.current.send(from, items, { dest: target.path })
        }
    }
    UiToast { id: toast; parent: card; anchors.margins: Theme.sp(4); onActionTriggered: settingsDialog.show("about") }
    Connections {
        target: Updater
        function onFound(version) { toast.show(qsTr("Flux FTP %1 is available").arg(version), false, qsTr("Show")) }
    }
    AskDialog { id: ask }
    ServerDialog { id: serverDialog; onDeleteRequested: site => window.deleteServer(site) }
    MergeDialog { id: merge; blocked: ask.visible || serverDialog.visible || settingsDialog.visible || rights.visible || search.visible || after.visible }
    RightsDialog { id: rights }
    SearchDialog {
        id: search
        onShowRequested: (side, dir, name) => {
            const view = side === "local" ? localView : remoteView
            view.pane.filter = ""
            view.pane.open(dir)
            window._wanted = { side, dir, name }
        }
    }
    AfterDialog { id: after; onQuitRequested: window.quit() }
    SettingsDialog { id: settingsDialog; onRestartRequested: { Updater.installOnQuit(true); window.close() } }
}
