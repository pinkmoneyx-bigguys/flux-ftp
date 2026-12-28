import QtQuick
import QtQuick.Layouts
import FluxFtp

// Permissions of files on the server: ticks and the number they make, whichever is handier
UiDialog {
    id: root

    property FilePane pane
    property var items: []
    property int mode: 0o644
    readonly property bool folders: items.some(i => i.kind === "dir")

    preferredWidth: 440
    title: items.length === 1 ? qsTr("Permissions of “%1”").arg(items[0].name) : qsTr("Permissions: %1").arg(Format.objects(items.length))

    function edit(from) {
        pane = from
        items = from.selectedItems()
        if (items.length === 0)
            return
        const text = items[0].perms ?? ""
        mode = text.length >= 9 ? parse(text.slice(-9)) : items[0].kind === "dir" ? 0o755 : 0o644
        inside.checked = false
        what.currentKey = "all"
        open()
        number.field.forceActiveFocus()
        number.field.selectAll()
    }
    // "rwxr-sr-t" to a number
    function parse(t) {
        let m = 0
        for (let i = 0; i < 9; ++i) {
            if (/[rwxst]/.test(t[i]))
                m |= 1 << (8 - i)
        }
        return m | (/s/i.test(t[2]) ? 0o4000 : 0) | (/s/i.test(t[5]) ? 0o2000 : 0) | (/t/i.test(t[8]) ? 0o1000 : 0)
    }
    function save() {
        pane.setRights(mode, folders && inside.checked ? what.currentKey : "")
        close()
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 4
        rowSpacing: Theme.sp(3)
        columnSpacing: Theme.sp(3)
        Item { Layout.fillWidth: true; implicitHeight: 1 }
        Repeater { model: [qsTr("Read"), qsTr("Write"), qsTr("Run")]; Label { required property string modelData; Layout.preferredWidth: 72; text: modelData; color: Theme.textDim; font.pixelSize: Theme.textXs; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight } }
        Repeater {
            model: 12
            Item {
                id: cell
                required property int index
                readonly property int row: Math.floor(index / 4)
                readonly property int bit: 1 << (8 - row * 3 - (index % 4 - 1))
                Layout.fillWidth: index % 4 === 0
                Layout.preferredWidth: index % 4 === 0 ? -1 : 72
                implicitHeight: 20
                Label { visible: cell.index % 4 === 0; anchors.verticalCenter: parent.verticalCenter; text: [qsTr("Owner"), qsTr("Group"), qsTr("Everyone")][cell.row]; font.weight: Font.Medium }
                UiCheckBox { visible: cell.index % 4 !== 0; anchors.centerIn: parent; checked: (root.mode & cell.bit) !== 0; onToggled: { root.mode ^= cell.bit; checked = Qt.binding(() => (root.mode & cell.bit) !== 0) } }
            }
        }
    }
    SettingLine {
        label: qsTr("As a number")
        UiInput {
            id: number
            objectName: "rightsNumber"
            implicitWidth: 92
            clearable: false
            text: root.mode.toString(8).padStart(3, "0")
            field.font.family: Theme.fontMono
            field.validator: RegularExpressionValidator { regularExpression: /[0-7]{0,4}/ }
            field.onTextEdited: if (text.length >= 3) { const t = text; root.mode = parseInt(t, 8); text = Qt.binding(() => field.activeFocus && parseInt(t, 8) === root.mode ? t : root.mode.toString(8).padStart(3, "0")) }
            onAccepted: root.save()
        }
    }
    CheckLine { id: inside; visible: root.folders; text: qsTr("Also change everything inside the folders") }
    UiSelect {
        id: what
        visible: root.folders && inside.checked
        Layout.fillWidth: true
        text: inside.text
        currentKey: "all"
        model: [{ key: "all", label: qsTr("Files and folders") }, { key: "files", label: qsTr("Only files") }, { key: "dirs", label: qsTr("Only folders") }]
    }

    footerItems: [
        UiButton { variant: "outline"; text: qsTr("Cancel"); onClicked: root.close() },
        UiButton { objectName: "rightsSave"; text: qsTr("Change"); onClicked: root.save() }
    ]
}
