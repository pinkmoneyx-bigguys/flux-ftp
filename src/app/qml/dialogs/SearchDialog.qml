import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Looks for files in a folder and everything below it, on either side
UiDialog {
    id: root

    property string side: "remote"
    readonly property bool remote: side === "remote"
    readonly property FilePane pane: remote ? Session.remote : Session.local
    property int task: 0
    property bool running: false
    property int looked: 0
    property string problem
    property bool searched: false
    readonly property var picked: list.currentIndex >= 0 && list.currentIndex < results.count ? results.get(list.currentIndex) : null

    signal showRequested(string side, string dir, string name)

    preferredWidth: 784
    title: qsTr("Find files")

    function begin(from) {
        side = from === "remote" && Session.ready ? "remote" : "local"
        where.text = pane.path
        open()
        name.field.forceActiveFocus()
        name.field.selectAll()
    }
    function turn(to) {
        side = to
        where.text = pane.path
        results.clear()
        searched = false
    }
    function day(text) {
        const m = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(text.trim())
        return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])).getTime() : null
    }
    function start() {
        if (where.text.trim() === "")
            return
        stop()
        results.clear()
        problem = ""
        looked = 0
        searched = true
        running = true
        task = Core.newTask()
        const mine = task
        const units = Number(size.text) > 0 ? Math.round(Number(size.text) * 1024 * 1024) : null
        const date = day(since.text)
        Core.call("search", { tab: Session.current.number, task: mine, remote, path: where.text.trim(), query: {
            name: name.text.trim(), kind: kind.currentKey, minSize: sizeSign.currentKey === "min" ? units : null, maxSize: sizeSign.currentKey === "max" ? units : null,
            after: sinceSign.currentKey === "after" ? date : null, before: sinceSign.currentKey === "before" ? date : null } }, (r, err) => {
            if (mine !== root.task)
                return
            root.running = false
            if (err && err.kind !== "cancelled")
                root.problem = err.message
        })
    }
    function stop() {
        if (running)
            Core.call("stop", { id: task })
        running = false
    }
    function item(r) { return { path: r.path, name: r.name, kind: r.kind, size: r.size < 0 ? null : r.size, modified: r.modified < 0 ? null : r.modified } }
    function send() { if (picked) Session.current.send(side, [item(picked)]) }
    function show() {
        if (!picked)
            return
        showRequested(side, picked.dir, picked.name)
        close()
    }
    onClosed: stop()

    ListModel { id: results }
    Connections {
        target: Core
        function onFound(id, items) {
            if (id !== root.task)
                return
            for (const i of items) {
                if (results.count < 5000)
                    results.append({ path: i.path, dir: i.dir, name: i.name, kind: i.kind, size: i.size ?? -1, modified: i.modified ?? -1 })
            }
        }
        function onTask(id, done, name) { if (id === root.task) root.looked = done }
    }

    UiTabs {
        currentKey: root.side
        visible: Session.ready
        model: [{ key: "remote", label: qsTr("On the server") }, { key: "local", label: qsTr("On this computer") }]
        onActivated: key => root.turn(key)
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(3)
        Field { label: qsTr("Name or mask"); UiInput { id: name; objectName: "searchName"; Layout.fillWidth: true; placeholderText: "*.php"; onAccepted: root.start() } }
        Field { label: qsTr("In this folder and below"); UiInput { id: where; objectName: "searchWhere"; Layout.fillWidth: true; onAccepted: root.start() } }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        UiSelect { id: kind; implicitWidth: 168; text: qsTr("What to look for"); currentKey: ""; model: [{ key: "", label: qsTr("Files and folders") }, { key: "file", label: qsTr("Only files") }, { key: "dir", label: qsTr("Only folders") }] }
        UiSelect { id: sizeSign; implicitWidth: 134; text: qsTr("Size"); currentKey: "min"; model: [{ key: "min", label: qsTr("Larger than") }, { key: "max", label: qsTr("Smaller than") }] }
        UiInput { id: size; implicitWidth: 58; clearable: false; placeholderText: qsTr("MB"); field.validator: DoubleValidator { bottom: 0; locale: "C" } }
        UiSelect { id: sinceSign; implicitWidth: 134; text: qsTr("Changed"); currentKey: "after"; model: [{ key: "after", label: qsTr("Changed after") }, { key: "before", label: qsTr("Changed before") }] }
        UiInput { id: since; Layout.fillWidth: true; Layout.minimumWidth: 104; clearable: false; placeholderText: "2026-01-31"; field.validator: RegularExpressionValidator { regularExpression: /[\d-]{0,10}/ } }
        UiButton { objectName: "searchGo"; variant: root.running ? "outline" : "default"; text: root.running ? qsTr("Stop") : qsTr("Find"); onClicked: root.running ? root.stop() : root.start() }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 300
        radius: Theme.radiusCtl
        color: Theme.inputFill
        border.width: 1
        border.color: Theme.border
        ListView {
            id: list
            objectName: "searchResults"
            anchors.fill: parent
            anchors.margins: 5
            clip: true
            model: results
            currentIndex: -1
            interactive: false
            activeFocusOnTab: true
            keyNavigationEnabled: true
            highlightMoveDuration: 0
            Keys.onReturnPressed: root.show()
            SmoothWheel { step: 100 }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 10 }
            delegate: Rectangle {
                id: hit
                required property int index
                required property string name
                required property string dir
                required property string kind
                required property double size
                required property double modified
                width: ListView.view.width
                height: 32
                radius: Theme.radiusSmall
                color: ListView.isCurrentItem ? Theme.muted : over.hovered ? Theme.alpha(Theme.muted, 0.5) : Theme.alpha(Theme.muted, 0)
                HoverHandler { id: over }
                TapHandler { onTapped: { list.currentIndex = hit.index; list.forceActiveFocus() } onDoubleTapped: root.show() }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 10
                    spacing: 10
                    Icon { path: hit.kind === "dir" ? Icons.folder : Icons.file; size: 14; strokeWidth: 1.8; color: hit.kind === "dir" ? Theme.warn : Theme.textDim }
                    Label { Layout.fillWidth: true; Layout.preferredWidth: 3; text: hit.name; elide: Text.ElideMiddle }
                    Label { Layout.fillWidth: true; Layout.preferredWidth: 4; text: hit.dir; color: Theme.textFaint; font.pixelSize: Theme.textXs; elide: Text.ElideMiddle }
                    Label { Layout.preferredWidth: 68; text: hit.kind === "dir" ? "" : Format.size(hit.size); color: Theme.textDim; font.family: Theme.fontMono; font.pixelSize: 12; horizontalAlignment: Text.AlignRight }
                    Label { Layout.preferredWidth: 122; text: Format.date(hit.modified); color: Theme.textDim; font.pixelSize: Theme.textXs; horizontalAlignment: Text.AlignRight }
                }
            }
        }
        Label {
            anchors.centerIn: parent
            width: parent.width - 40
            visible: results.count === 0
            text: root.problem !== "" ? root.problem : root.running ? qsTr("Searching…") : root.searched ? qsTr("Nothing found") : qsTr("An empty name finds everything that fits the other conditions")
            color: root.problem !== "" ? Theme.error : Theme.textFaint
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }

    footerLeftItems: RowLayout {
        spacing: 8
        UiSpinner { size: 13; visible: root.running }
        Label { visible: results.count > 0; text: qsTr("Found: %1").arg(Languages.number(results.count)); color: Theme.textDim }
    }
    footerItems: [
        UiButton { objectName: "searchShow"; variant: "outline"; enabled: root.picked !== null; text: qsTr("Show in its folder"); onClicked: root.show() },
        UiButton { enabled: root.picked !== null && Session.ready; iconPath: root.remote ? Icons.download : Icons.upload; text: root.remote ? qsTr("Download") : qsTr("Upload"); onClicked: root.send() },
        UiButton { variant: "outline"; text: qsTr("Close"); onClicked: root.close() }
    ]
}
