pragma Singleton
import QtQuick
import FluxFtp

// What the settings window changes, kept in settings.ini under "Transfer/". Every change goes to the core at
// once and counts for all that starts after it.
QtObject {
    id: options

    readonly property var defaults: ({
        timeout: 20, retries: 2, retryDelay: 5, upLimit: 0, downLimit: 0, transfers: 4, uploads: 0, downloads: 0,
        onUpload: "ask", onDownload: "ask", safeUpload: false, keepTimes: true,
        activeMode: false, activeAddress: "", activeFrom: 0, activeTo: 0,
        proxyKind: "", proxyHost: "", proxyPort: 1080, proxyUser: "",
        filters: "", masks: "", editor: "", editUpload: "ask", doubleClick: "transfer",
        localHidden: false, remoteHidden: true, tree: true
    })
    property var values: {
        const v = {}
        for (const key in defaults)
            v[key] = UiSettings.setting("Transfer/" + key, defaults[key])
        return v
    }
    function set(key, value) {
        if (values[key] === value)
            return
        UiSettings.setSetting("Transfer/" + key, value)
        const next = Object.assign({}, values)
        next[key] = value
        values = next
        apply()
    }

    // --- Names that are left out ------------------------------------------------------------------
    // Ready-made sets; `filters` holds the keys of those that are on, `masks` the user's own
    readonly property var filterSets: [
        { key: "vcs", masks: [".git/", ".svn/", ".hg/", "CVS/"] },
        { key: "node", masks: ["node_modules/"] },
        { key: "system", masks: ["Thumbs.db", "desktop.ini", ".DS_Store", "__MACOSX/"] },
        { key: "temp", masks: ["*.tmp", "*.bak", "*~", "~$*"] }
    ]
    readonly property var activeSets: values.filters.split(" ").filter(k => k !== "")
    readonly property var skip: {
        const own = values.masks.split(/[;\n]/).map(m => m.trim()).filter(m => m !== "")
        return filterSets.filter(s => activeSets.includes(s.key)).reduce((all, s) => all.concat(s.masks), []).concat(own)
    }
    function toggleSet(key, on) {
        set("filters", activeSets.filter(k => k !== key).concat(on ? [key] : []).join(" "))
    }

    function apply() {
        const v = values
        Core.call("configure", {
            timeout: v.timeout, retries: v.retries, retryDelay: v.retryDelay, upLimit: v.upLimit * 1024, downLimit: v.downLimit * 1024,
            transfers: v.transfers, uploads: v.uploads, downloads: v.downloads, onUpload: v.onUpload, onDownload: v.onDownload,
            safeUpload: v.safeUpload, keepTimes: v.keepTimes, activeMode: v.activeMode, activeAddress: v.activeAddress,
            activePorts: [v.activeFrom, v.activeTo],
            proxy: { kind: v.proxyKind, host: v.proxyHost, port: v.proxyPort, user: v.proxyUser },
            skipLocal: skip, skipRemote: skip
        })
    }

    // What to do once the queue is empty. Not kept: a forgotten "Shut down" must not strike tomorrow.
    property string afterQueue: ""
}
