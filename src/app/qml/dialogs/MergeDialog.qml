import QtQuick
import QtQuick.Layouts
import FluxFtp

// Files that are already at the destination. Folders are always merged; the only question is what happens to
// files with the same names. One answer for the whole batch, or file by file.
UiDialog {
    id: root

    readonly property var batch: Transfers.asking
    // the last question stays on show while the dialog fades away
    property var shown: ({})
    readonly property var q: shown.question ?? ({ count: 0, file: {} })
    readonly property bool up: shown.direction === "upload"
    property bool blocked: false
    property bool byFile: false
    property bool chosen: false // the person has picked an answer: the recommended one no longer replaces it
    property string action: "changed"
    readonly property bool single: q.count === 1 && !q.scanning
    readonly property bool files: byFile || single
    readonly property var file: q.file ?? ({})

    preferredWidth: 520
    onOpened: go.forceActiveFocus(Qt.TabFocusReason)
    onBatchChanged: {
        const asks = batch.question !== undefined && batch.question !== null
        if (asks) {
            if (shown.id !== batch.id) {
                byFile = false
                chosen = false
                always.checked = false
            }
            shown = batch
            if (!chosen)
                action = "changed"
        }
        if (asks && !visible && !blocked)
            open()
        else if (!asks && visible)
            close()
    }
    onBlockedChanged: if (!blocked) batchChanged()
    // Esc puts the question off; the batch keeps waiting in the queue with a button to decide
    onClosed: if (batch.id !== undefined && batch.id === shown.id) Transfers.postpone(shown.id)

    title: single ? qsTr("“%1” is already there").arg(file.name ?? "")
         : up ? qsTr("“%1” already has files with these names: %2").arg(shown.siteName ?? "").arg(q.count)
              : qsTr("This computer already has files with these names: %1").arg(q.count)
    description: up ? qsTr("Folders are merged: everything else on the server stays where it is.") : qsTr("Folders are merged: everything else on this computer stays where it is.")

    function answer(how) {
        if (files)
            Core.call("batch_answer", { id: shown.id, action: how, file: file.id })
        else
            Core.call("batch_answer", { id: shown.id, action: how })
        if (always.checked)
            Options.set(up ? "onUpload" : "onDownload", how)
    }

    // --- The whole batch -------------------------------------------------------------------------
    RowLayout {
        visible: !root.files
        Layout.fillWidth: true
        spacing: Theme.sp(2)
        component Count: Rectangle {
            property string label
            property int value
            property color tint
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: 58
            radius: Theme.radiusCtl
            color: Theme.inputFill
            border.width: 1
            border.color: Theme.border
            Column {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24
                spacing: 2
                RollingText { text: Languages.number(parent.parent.value); value: parent.parent.value; color: parent.parent.tint; font.family: Theme.fontMono; font.pixelSize: 17 }
                Label { width: parent.width; text: parent.parent.label; color: Theme.textDim; font.pixelSize: Theme.textXs; elide: Text.ElideRight }
            }
        }
        Count { label: qsTr("New, will be added"); value: root.q.fresh ?? 0; tint: Theme.success }
        Count { label: qsTr("Changed"); value: root.q.changed ?? 0; tint: Theme.warn }
        Count { label: qsTr("Identical"); value: root.q.same ?? 0; tint: Theme.text }
    }
    RowLayout {
        visible: !root.files && root.q.scanning === true
        spacing: 8
        UiSpinner { size: 13; visible: parent.visible }
        Label { text: qsTr("Folders are still being read, the numbers will grow"); color: Theme.textDim; font.pixelSize: Theme.textXs }
    }
    ColumnLayout {
        visible: !root.files
        Layout.fillWidth: true
        spacing: 2
        Repeater {
            model: [
                { key: "changed", label: qsTr("Replace what has changed"), hint: qsTr("Files whose size differs or that are newer here") , down: qsTr("Files whose size differs or that are newer on the server") },
                { key: "newer", label: qsTr("Replace only older files"), hint: qsTr("Newer files at the destination stay") },
                { key: "replace", label: qsTr("Replace all of them"), hint: qsTr("Even those that look the same") },
                { key: "rename", label: qsTr("Keep both"), hint: qsTr("The new ones get a number in the name") },
                { key: "skip", label: qsTr("Do not replace anything"), hint: qsTr("Only new files are added") }
            ]
            UiRadio {
                required property var modelData
                objectName: "merge_" + modelData.key
                Layout.fillWidth: true
                text: modelData.label
                hint: !root.up && modelData.down ? modelData.down : modelData.hint
                checked: root.action === modelData.key
                onClicked: { root.action = modelData.key; root.chosen = true }
            }
        }
    }

    // --- One file --------------------------------------------------------------------------------
    Label {
        visible: root.files && !root.single
        Layout.fillWidth: true
        font.weight: Font.Medium
        text: root.file.name ?? ""
        elide: Text.ElideMiddle
    }
    RowLayout {
        visible: root.files
        Layout.fillWidth: true
        spacing: Theme.sp(2)
        component Side: Rectangle {
            property string label
            property var size
            property var modified
            property bool newer
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: 92
            radius: Theme.radiusCtl
            color: Theme.inputFill
            border.width: 1
            border.color: Theme.border
            Column {
                x: 12
                y: 11
                width: parent.width - 24
                spacing: 4
                Label { text: parent.parent.label; color: Theme.textDim; font.pixelSize: Theme.textXs }
                Label { text: Format.size(parent.parent.size); font.family: Theme.fontMono; font.pixelSize: 15 }
                Label { width: parent.width; text: Format.date(parent.parent.modified) + (parent.parent.newer ? "  " + qsTr("newer") : ""); color: parent.parent.newer ? Theme.success : Theme.textDim; font.pixelSize: Theme.textXs; elide: Text.ElideRight }
            }
        }
        Side { label: qsTr("Being transferred", "the file on its way, as opposed to the one already there"); size: root.file.size; modified: root.file.modified; newer: root.file.newer === true }
        Icon { path: Icons.forward; size: 16; color: Theme.textFaint }
        Side { label: qsTr("Already there", "the file at the destination"); size: root.file.thereSize; modified: root.file.thereModified; newer: false }
    }
    CheckLine {
        id: always
        visible: !root.files
        text: root.up ? qsTr("Do this with every upload without asking") : qsTr("Do this with every download without asking")
    }

    footerLeftItems: [
        UiButton { objectName: "mergeByFile"; visible: !root.single; variant: "ghost"; text: root.byFile ? qsTr("One answer for all") : qsTr("File by file"); onClicked: { root.byFile = !root.byFile; if (root.byFile) always.checked = false } },
        UiButton { visible: root.single; variant: "ghost"; text: qsTr("Later"); onClicked: root.close() }
    ]
    footerItems: [
        UiButton { objectName: "mergeStop"; visible: !root.files; variant: "outline"; text: qsTr("Cancel the transfer"); onClicked: Core.call("batch_remove", { id: root.shown.id }) },
        UiButton { id: go; objectName: "mergeGo"; visible: !root.files; text: qsTr("Continue"); onClicked: root.answer(root.action) },
        UiButton { visible: root.files; variant: "outline"; text: qsTr("Skip"); onClicked: root.answer("skip") },
        UiButton { visible: root.files; variant: "outline"; text: qsTr("Keep both"); onClicked: root.answer("rename") },
        UiButton { objectName: "mergeReplace"; visible: root.files; text: qsTr("Replace"); onClicked: root.answer("replace") }
    ]
}
