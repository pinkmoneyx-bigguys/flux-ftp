pragma Singleton
import QtQuick

// Numbers, dates and words used all over the interface
QtObject {
    function size(bytes) {
        if (bytes === undefined || bytes === null || bytes < 0)
            return "—"
        const units = [qsTr("%1 B"), qsTr("%1 KB"), qsTr("%1 MB"), qsTr("%1 GB"), qsTr("%1 TB")]
        let i = 0
        while (bytes >= 1000 && i < units.length - 1) {
            bytes /= 1024
            ++i
        }
        return units[i].arg(Languages.number(bytes, i > 0 && bytes < 10 ? 1 : 0))
    }
    function speed(v) {
        return v > 0 ? qsTr("%1/s", "speed: 3 MB/s").arg(size(v)) : "—"
    }
    function eta(sec) {
        if (sec === undefined || sec === null)
            return "—"
        if (sec < 60)
            return qsTr("%1 s", "seconds").arg(Math.max(1, Math.round(sec)))
        const m = Math.round(sec / 60)
        return m < 60 ? qsTr("%1 min").arg(m) : qsTr("%1 h %2 min").arg(Math.floor(m / 60)).arg(m % 60)
    }
    function date(ms) { return ms === undefined || ms === null || ms < 0 ? "—" : Languages.date(ms) }
    function files(n) { return qsTr("%n file(s)", "", n) }
    function objects(n) { return qsTr("%n item(s)", "", n) }
    function type(name, kind) {
        if (kind === "dir") return qsTr("Folder")
        if (kind === "link") return qsTr("Link")
        if (kind === "drive") return qsTr("Drive")
        const dot = name.lastIndexOf(".")
        return dot > 0 ? name.slice(dot + 1).toUpperCase() : qsTr("File")
    }

    readonly property var securityModes: [
        { key: "auto", label: qsTr("Encrypt if the server can") }, { key: "require", label: qsTr("Only encrypted (FTPS)") },
        { key: "implicit", label: qsTr("Implicit FTPS (port 990)") }, { key: "plain", label: qsTr("No encryption") }
    ]
    // what can be done with files whose names are taken
    readonly property var actions: [
        { key: "ask", label: qsTr("Ask") }, { key: "changed", label: qsTr("Replace what has changed") }, { key: "newer", label: qsTr("Replace older files") },
        { key: "size", label: qsTr("Replace if the size differs") }, { key: "replace", label: qsTr("Replace everything") },
        { key: "resume", label: qsTr("Continue cut files") }, { key: "rename", label: qsTr("Keep both") }, { key: "skip", label: qsTr("Skip") }
    ]
    readonly property var siteColors: ["", "red", "orange", "yellow", "green", "cyan", "blue", "violet"]
    function siteColor(key) {
        return ({ red: Theme.error, orange: Theme.orange, yellow: Theme.warn, green: Theme.success, cyan: Theme.cyan, blue: Theme.info, violet: Theme.violet })[key] ?? Theme.textDim
    }

    // Kind of a file: icon and tint of its tile
    readonly property var _kinds: ({
        dir: [Icons.folder, "warn"], drive: [Icons.drive, "textDim"], link: [Icons.link, "cyan"],
        archive: [Icons.archive, "success"], image: [Icons.image, "violet"], video: [Icons.film, "pink"],
        audio: [Icons.music, "cyan"], code: [Icons.code, "info"], doc: [Icons.docText, "textDim"],
        exe: [Icons.app, "orange"], file: [Icons.file, "textDim"]
    })
    function kindIcon(category) { return (_kinds[category] ?? _kinds.file)[0] }
    function kindColor(category) { return Theme[(_kinds[category] ?? _kinds.file)[1]] }
}
