import QtQuick
import FluxFtp

// One tab: a connection with its two panes. Questions go out as signals of Session, the dialogs live in Main.qml.
QtObject {
    id: me

    // number of the connection in the core
    property int number: 1
    readonly property FilePane local: FilePane {
        skip: Options.skip
        showHidden: Options.values.localHidden
        peer: me.remote
        compareMode: me.compare
        hideSame: me.hideSame
        onNavigated: me.followed("local")
    }
    readonly property FilePane remote: FilePane {
        remote: true
        tab: me.number
        skip: Options.skip
        showHidden: Options.values.remoteHidden
        peer: me.local
        compareMode: me.compare
        hideSame: me.hideSame
        onNavigated: me.followed("remote")
    }
    readonly property FolderTree localTree: FolderTree { pane: Options.values.tree ? me.local : null }
    readonly property FolderTree remoteTree: FolderTree { pane: Options.values.tree ? me.remote : null }

    // "off", "connecting", "ready"
    property string status: "off"
    property var site: null
    property string phase: "tcp"
    property bool encrypted: false
    // how the last attempt ended
    property string error: ""
    // what the connection form is to ask for: {site, message}
    property var form: null
    readonly property bool ready: status === "ready"
    readonly property string siteName: site ? Session.label(site) : ""

    // --- Connecting ------------------------------------------------------------------------------
    function connectTo(target, password) {
        if (status === "ready")
            leave()
        site = target
        error = ""
        form = null
        phase = "tcp"
        status = "connecting"
        Core.call("connect", { tab: number, id: target.id, password: password ?? null }, (r, err) => {
            if (err) {
                if (err.kind === "cancelled")
                    return
                status = "off"
                if (err.kind === "login" || err.kind === "password")
                    form = { site: target, message: err.kind === "login" ? err.message : "" }
                else if (err.fingerprint || err.kind === "insecure" || err.kind === "downgrade")
                    Session.trustAsked(me, target, err.kind, err.fingerprint ?? "", password ?? null)
                else
                    error = err.message
                return
            }
            encrypted = r.encrypted
            phase = "ready"
            if (target.local !== "")
                local.open(target.local)
            remote.present(r.path, r.entries)
            // the line gets to the server before its list opens
            arrival.start()
        })
    }
    readonly property Timer arrival: Timer {
        interval: Theme.reducedMotion ? 1 : 420
        onTriggered: {
            if (me.status !== "connecting")
                return
            me.status = "ready"
            if (me.site.sync)
                me.link(true)
        }
    }
    function leave() {
        remote.reset()
        encrypted = false
        linked = false
    }
    // The queue goes on: transfers have connections of their own
    function disconnect() {
        status = "off"
        arrival.stop()
        leave()
        Core.call("disconnect", { tab: number })
    }
    readonly property Connections _phases: Connections {
        target: Core
        function onPhase(number, name) {
            if (number === me.number && me.status === "connecting" && me.phase !== "ready")
                me.phase = name
        }
    }

    // --- Both panes together ---------------------------------------------------------------------
    // "", "size" or "date"
    property string compare: ""
    property bool hideSame: false
    // walking through the folders on both sides at once
    property bool linked: false
    property string _localBase
    property string _remoteBase
    function link(on) {
        linked = on && ready && !local.atDrives
        _localBase = local.path
        _remoteBase = remote.path
    }
    function followed(side) {
        if (!linked)
            return
        const from = side === "local" ? local : remote, to = side === "local" ? remote : local
        const base = side === "local" ? _localBase : _remoteBase, other = side === "local" ? _remoteBase : _localBase
        const part = _below(base, from.path)
        if (part === null) {
            linked = false
            Session.toast(qsTr("Folders are no longer opened together: you left the ones you started from"), false)
            return
        }
        const sep = side === "local" ? "/" : "\\"
        const target = part === "" ? other : (other.endsWith(sep) ? other : other + sep) + part.split(/[\\/]/).join(sep)
        if (to.path !== target)
            to.open(target)
    }
    // "css/img" for a folder inside `base`, "" for itself, null for one outside
    function _below(base, path) {
        if (path === base)
            return ""
        const b = /[\\/]$/.test(base) ? base : base + (base.startsWith("/") ? "/" : "\\")
        return path.startsWith(b) ? path.slice(b.length) : null
    }

    // --- Transfers -------------------------------------------------------------------------------
    // Sends objects of the pane `from` ("local" | "remote") to the other side.
    // more: {dest: another folder, hold: add without starting, action: what to do with taken names}
    function send(from, items, more) {
        if (!ready || items.length === 0)
            return
        const to = from === "local" ? remote : local
        const dest = more?.dest ?? to.path
        if (from === "remote" && dest === "")
            return Session.toast(qsTr("Open a drive or a folder to download to first"), true)
        if (items.some(i => i.kind === "drive"))
            return Session.toast(qsTr("A whole drive cannot be sent: open it and choose folders"), true)
        const clean = items.map(i => ({ path: i.path, name: i.name, kind: i.kind, size: i.size ?? null, modified: i.modified ?? null }))
        Core.call("enqueue", { tab: number, direction: from === "local" ? "upload" : "download", items: clean, dest,
            action: more?.action ?? null, hold: more?.hold ?? false }, (id, err) => {
            if (err)
                Session.toast(err.message, true)
            else
                Session.launched(from, items)
        })
    }
}
