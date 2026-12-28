pragma Singleton
import QtQuick

// Состояние программы: список серверов, подключение, две панели и отправка файлов между ними.
// Вопросы пользователю уходят сигналами — диалоги живут в Main.qml.
QtObject {
    id: session

    readonly property FilePane local: FilePane {}
    readonly property FilePane remote: FilePane { remote: true }
    function pane(side) { return side === "local" ? local : remote }

    property var sites: []
    property bool sitesLoaded: false
    // "off", "connecting", "ready"
    property string status: "off"
    property var site: null
    property string phase: "tcp"
    property bool encrypted: false
    // чем закончилась последняя попытка
    property string error: ""
    // что показать в форме подключения: {site, message, password: нужно ввести пароль}
    property var form: null

    readonly property bool ready: status === "ready"
    readonly property string siteName: site ? label(site) : ""
    function label(s) { return s.name !== "" ? s.name : s.host }

    signal certificateAsked(var site, string fingerprint, bool changed, var password)
    signal conflictAsked(var names, bool folders, string side, var answer)
    signal leaveAsked(int active, var answer)
    signal toast(string text, bool isError)
    // партия ушла в очередь: можно запускать перелёт из строк
    signal launched(string from, var items)

    // --- Серверы --------------------------------------------------------------------------------
    function loadSites(then) {
        Core.call("sites", {}, list => {
            sites = list ?? []
            sitesLoaded = true
            if (site)
                site = sites.find(s => s.id === site.id) ?? site
            if (then)
                then()
        })
    }
    function blank() {
        return { id: "", name: "", host: "", port: 21, user: "", security: "auto", path: "", parallel: 3, pin: null, remembered: true }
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
        if (site && site.id === id && status !== "off")
            _disconnect()
        if (form && form.site && form.site.id === id)
            form = null
        Core.call("site_delete", { id }, (r, err) => {
            if (err)
                toast(err.message, true)
            loadSites()
        })
    }

    // ftp://имя:пароль@адрес:порт/папка или просто адрес:порт
    function parseAddress(text) {
        const out = {}
        let s = text.trim()
        const scheme = /^(ftps?|ftpes):\/\//i.exec(s)
        if (scheme) {
            out.security = scheme[1].toLowerCase() === "ftps" ? "implicit" : scheme[1].toLowerCase() === "ftpes" ? "require" : "auto"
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
        }
        out.host = s.replace(/^\[|\]$/g, "")
        return out
    }
    function _decode(s) {
        try { return decodeURIComponent(s) } catch (e) { return s }
    }

    // --- Подключение ----------------------------------------------------------------------------
    function connectTo(target, password) {
        const active = Transfers.activeCount
        if (status === "ready" && active > 0) {
            leaveAsked(active, yes => { if (yes) _connect(target, password) })
            return
        }
        _connect(target, password)
    }
    function _connect(target, password) {
        if (status === "ready")
            _leaveRemote()
        site = target
        error = ""
        form = null
        phase = "tcp"
        status = "connecting"
        Core.call("connect", { id: target.id, password: password ?? null }, (r, err) => {
            if (err) {
                if (err.kind === "cancelled")
                    return
                status = "off"
                if (err.fingerprint)
                    certificateAsked(target, err.fingerprint, err.kind === "cert-changed", password ?? null)
                else if (err.kind === "login" || err.kind === "password")
                    form = { site: target, message: err.kind === "login" ? err.message : "", password: true }
                else
                    error = err.message
                return
            }
            encrypted = r.encrypted
            phase = "ready"
            remote.present(r.path, r.entries)
            // линия успевает дойти до сервера, прежде чем откроется список
            arrival.start()
        })
    }
    readonly property Timer arrival: Timer {
        interval: Theme.reducedMotion ? 1 : 420
        onTriggered: if (session.status === "connecting") session.status = "ready"
    }
    function trust(target, fingerprint, password) {
        Core.call("site_trust", { id: target.id, fingerprint }, () => loadSites(() => _connect(sites.find(s => s.id === target.id) ?? target, password)))
    }
    function _leaveRemote() {
        Transfers.clear()
        remote.reset()
        encrypted = false
    }
    function _disconnect() {
        status = "off"
        arrival.stop()
        _leaveRemote()
        Core.call("disconnect")
    }
    function disconnect() {
        if (status === "ready" && Transfers.activeCount > 0)
            leaveAsked(Transfers.activeCount, yes => { if (yes) _disconnect() })
        else
            _disconnect()
    }
    readonly property Connections _phases: Connections {
        target: Core
        function onPhase(name) {
            if (session.status === "connecting" && session.phase !== "ready")
                session.phase = name
        }
    }

    // --- Передачи -------------------------------------------------------------------------------
    // Отправляет объекты из панели `from` ("local" | "remote") на другую сторону
    function send(from, items, dest) {
        if (!ready || items.length === 0)
            return
        const to = from === "local" ? "remote" : "local"
        const folder = dest ?? pane(to).path
        if (to === "local" && folder === "") {
            toast("Сначала откройте диск или папку, куда скачать", true)
            return
        }
        if (items.some(i => i.kind === "drive")) {
            toast("Диск целиком отправить нельзя: откройте его и выберите папки", true)
            return
        }
        const direction = from === "local" ? "upload" : "download"
        const names = items.map(i => i.name)
        // ядро принимает только свои поля
        const clean = items.map(i => ({ path: i.path, name: i.name, kind: i.kind, size: i.size, modified: i.modified }))
        const go = policy => Core.call("enqueue", { direction, items: clean, dest: folder, policy }, (id, err) => {
            if (err)
                toast(err.message, true)
        })
        Core.call("conflicts", { direction, dest: folder, names }, (taken, err) => {
            if (err) {
                toast(err.message, true)
            } else if (taken.length > 0) {
                const folders = items.some(i => i.kind === "dir" && taken.includes(i.name))
                conflictAsked(taken, folders, to, policy => {
                    if (policy !== "") {
                        launched(from, items)
                        go(policy)
                    }
                })
            } else {
                launched(from, items)
                go("replace")
            }
        })
    }
    // Файлы партии уже на месте: показываем их, если открыта та самая папка
    function show(batch) {
        const p = batch.direction === "upload" ? remote : local
        if (p.path === batch.dest)
            p.refresh(batch.landed)
    }
}
