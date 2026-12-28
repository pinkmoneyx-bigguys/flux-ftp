pragma Singleton
import QtQuick
import FluxFtp

// State of the program: the server list and the tabs. Most of it is that of the tab in front.
QtObject {
    id: session

    // --- Tabs ------------------------------------------------------------------------------------
    readonly property SessionTab _first: SessionTab {}
    property var tabs: [_first]
    property int index: 0
    readonly property SessionTab current: tabs[Math.max(0, Math.min(index, tabs.length - 1))]
    property int _numbers: 1
    readonly property Component _maker: Component { SessionTab {} }

    readonly property FilePane local: current.local
    readonly property FilePane remote: current.remote
    readonly property FolderTree localTree: current.localTree
    readonly property FolderTree remoteTree: current.remoteTree
    readonly property string status: current.status
    readonly property bool ready: current.ready
    readonly property var site: current.site
    readonly property string siteName: current.siteName
    readonly property string phase: current.phase
    readonly property bool encrypted: current.encrypted
    readonly property string error: current.error
    readonly property var form: current.form
    function pane(side) { return side === "local" ? local : remote }

    function newTab() {
        const t = _maker.createObject(session, { number: ++_numbers })
        t.local.open(local.path)
        tabs = tabs.concat([t])
        index = tabs.length - 1
        return t
    }
    function closeTab(at) {
        const t = tabs[at]
        t.disconnect()
        if (tabs.length === 1) {
            t.site = null
            t.error = ""
            t.form = null
            return
        }
        const front = current
        tabs = tabs.filter((x, i) => i !== at)
        index = front === t ? Math.min(at, tabs.length - 1) : tabs.indexOf(front)
        if (t !== _first)
            t.destroy(1000)
    }
    function step(by) { index = (index + by + tabs.length) % tabs.length }

    signal trustAsked(var tab, var site, string kind, string fingerprint, var password)
    signal toast(string text, bool isError)
    // a batch went into the queue: tiles can take off from their rows
    signal launched(string from, var items)

    // --- Servers ---------------------------------------------------------------------------------
    property var sites: []
    property bool sitesLoaded: false
    function label(s) { return s.name !== "" ? s.name : s.host }
    function siteOf(id) { return sites.find(s => s.id === id) ?? null }
    function loadSites(then) {
        Core.call("sites", {}, list => {
            sites = list ?? []
            sitesLoaded = true
            for (const t of tabs) {
                if (t.site)
                    t.site = siteOf(t.site.id) ?? t.site
            }
            if (then)
                then()
        })
    }
    function blank() {
        return { id: "", name: "", folder: "", color: "", notes: "", protocol: "ftp", host: "", port: 21, user: "", auth: "password", key: "",
            security: "auto", mode: "auto", encoding: "", offset: 0, path: "", local: "", sync: false, parallel: 3, bookmarks: [], pin: null,
            remembered: true, plainOk: false, encrypted: false }
    }
    function saveSite(value, password, then) {
        Core.call("site_save", { site: value, password: password ?? null }, (saved, err) => {
            if (err)
                toast(err.message, true)
            else
                loadSites(() => then && then(saved))
        })
    }
    function deleteSite(id) {
        for (const t of tabs) {
            if (t.site && t.site.id === id) {
                if (t.status !== "off")
                    t.disconnect()
                t.form = null
                t.error = ""
                t.site = null
            }
        }
        Core.call("site_delete", { id }, (r, err) => {
            if (err)
                toast(err.message, true)
            loadSites()
        })
    }

    // Opens a server: in its own tab if it has one, else here when this tab is free, else in a new tab
    function open(target, password, fresh) {
        const at = fresh ? -1 : tabs.findIndex(t => t.site && t.site.id === target.id && t.status !== "off")
        if (at >= 0) {
            index = at
            return
        }
        (current.status === "off" && !fresh ? current : newTab()).connectTo(target, password)
    }
    function trust(tab, target, kind, fingerprint, password) {
        const plain = kind === "insecure" || kind === "downgrade"
        Core.call(plain ? "site_allow_plain" : "site_trust", plain ? { id: target.id } : { id: target.id, fingerprint }, (r, err) => {
            if (err)
                return toast(err.message, true)
            loadSites(() => tab.connectTo(siteOf(target.id) ?? target, password))
        })
    }

    // sftp://name:password@host:port/folder, or just host:port
    function parseAddress(text) {
        const out = {}
        let s = text.trim()
        const scheme = /^(ftps?|ftpes|sftp):\/\//i.exec(s)
        if (scheme) {
            const kind = scheme[1].toLowerCase()
            out.protocol = kind === "sftp" ? "sftp" : "ftp"
            out.security = kind === "ftps" ? "implicit" : kind === "ftpes" ? "require" : "auto"
            s = s.slice(scheme[0].length)
            const slash = s.indexOf("/")
            if (slash >= 0) {
                const path = _decode(s.slice(slash))
                if (path !== "/")
                    out.path = path
                s = s.slice(0, slash)
            }
            const at = s.lastIndexOf("@")
            if (at >= 0) {
                const who = s.slice(0, at), colon = who.indexOf(":")
                out.user = _decode(colon < 0 ? who : who.slice(0, colon))
                if (colon >= 0)
                    out.password = _decode(who.slice(colon + 1))
                s = s.slice(at + 1)
            }
        }
        s = s.replace(/\/+$/, "")
        const port = /^(\[[^\]]+\]|[^:]+):(\d{1,5})$/.exec(s)
        if (port && Number(port[2]) > 0 && Number(port[2]) < 65536) {
            out.port = Number(port[2])
            s = port[1]
        } else if (out.security === "implicit") {
            out.port = 990
        } else if (out.protocol === "sftp") {
            out.port = 22
        }
        out.host = s.replace(/^\[|\]$/g, "")
        return out
    }
    function _decode(s) {
        try { return decodeURIComponent(s) } catch (e) { return s }
    }
    // The address of an object on the server, without the password
    function linkTo(path) {
        const s = site
        const scheme = s.protocol === "sftp" ? "sftp" : s.security === "implicit" ? "ftps" : "ftp"
        const usual = { sftp: 22, ftps: 990, ftp: 21 }[scheme]
        const who = s.user !== "" && s.auth !== "anonymous" ? encodeURIComponent(s.user) + "@" : ""
        const host = s.host.includes(":") ? "[" + s.host + "]" : s.host
        return scheme + "://" + who + host + (s.port === usual ? "" : ":" + s.port) + path.split("/").map(encodeURIComponent).join("/")
    }

    // --- Transfers -------------------------------------------------------------------------------
    // Files of a batch have arrived: shown wherever that folder is open
    function show(batch) {
        for (const t of tabs) {
            const up = batch.direction === "upload"
            const p = up ? t.remote : t.local
            if (p.path === batch.dest && p.ready && (!up || (t.site && t.site.id === batch.site)))
                p.refresh(batch.landed)
        }
    }
    readonly property Binding _lanes: Binding { target: Transfers; property: "site"; value: session.site ? session.site.id : "" }

    // --- Files opened from a server --------------------------------------------------------------
    property int opening: 0
    function edit(item) {
        ++opening
        Core.call("edit_open", { tab: current.number, item: { path: item.path, name: item.name, kind: item.kind, size: item.size, modified: item.modified } }, (copy, err) => {
            --opening
            if (err)
                toast(err.message, true)
            else if (!Desktop.edit(copy.local, Options.values.editor))
                toast(qsTr("The editor did not start. Choose another one in the settings."), true)
        })
    }
}
