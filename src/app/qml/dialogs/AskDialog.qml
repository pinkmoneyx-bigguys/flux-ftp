import QtQuick
import QtQuick.Layouts
import FluxFtp

// A question with buttons: ask({title, text, lines, fields, actions, cancel}, answer).
//   lines    names, or {name, message}, shown as a list
//   fields   [{label, text, secret}] to fill in
//   actions  [{key, text, variant}]
// answer(key, values) gets "" when cancelled. A question that comes while another is open waits for its turn.
UiDialog {
    id: root

    property var actions: []
    property var lines: []
    property var fields: []
    property string cancelText
    property var _waiting: []
    property var _answer: null

    preferredWidth: 460
    bare: lines.length === 0 && fields.length === 0

    function ask(options, answer) {
        if (visible) {
            _waiting.push([options, answer])
            return
        }
        title = options.title
        description = options.text ?? ""
        lines = options.lines ?? []
        fields = options.fields ?? []
        actions = options.actions
        cancelText = options.cancel ?? qsTr("Cancel")
        _answer = answer
        open()
        if (fields.length > 0)
            inputs.itemAt(0).input.field.forceActiveFocus()
        else // Enter does nothing by itself, unless the question says that it is safe
            (answers.itemAt(actions.findIndex(a => a.safe)) ?? cancel).forceActiveFocus(Qt.TabFocusReason)
    }
    function reply(key) {
        const f = _answer, values = fields.map((x, i) => inputs.itemAt(i).input.text)
        _answer = null
        close()
        if (f)
            f(key, values)
    }
    onClosed: {
        if (_answer)
            reply("")
        fields = []
        const next = _waiting.shift()
        if (next)
            Qt.callLater(() => root.ask(next[0], next[1]))
    }

    Repeater {
        id: inputs
        model: root.fields.length
        Field {
            required property int index
            readonly property alias input: box
            label: root.fields[index]?.label ?? ""
            UiInput {
                id: box
                objectName: "answerField"
                Layout.fillWidth: true
                text: root.fields[parent.parent.index]?.text ?? ""
                field.echoMode: root.fields[parent.parent.index]?.secret ? TextInput.Password : TextInput.Normal
                onAccepted: root.reply(root.actions[0].key)
            }
        }
    }

    Rectangle {
        visible: root.lines.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(190, list.contentHeight + 12)
        radius: Theme.radiusCtl
        color: Theme.inputFill
        border.width: 1
        border.color: Theme.border
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            model: root.lines
            SmoothWheel { step: 80 }
            delegate: Column {
                id: entry
                required property var modelData
                width: ListView.view.width
                padding: 4
                Label {
                    width: parent.width - 8
                    text: entry.modelData.name ?? entry.modelData
                    elide: Text.ElideMiddle
                }
                Label {
                    visible: entry.modelData.message !== undefined
                    width: parent.width - 8
                    text: entry.modelData.message ?? ""
                    color: Theme.textDim
                    font.pixelSize: Theme.textXs
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    footerItems: [
        UiButton { id: cancel; objectName: "answer_cancel"; variant: "outline"; text: root.cancelText; onClicked: root.reply("") },
        Repeater {
            id: answers
            model: root.actions
            UiButton {
                required property var modelData
                objectName: "answer_" + modelData.key
                variant: modelData.variant ?? "default"
                text: modelData.text
                onClicked: root.reply(modelData.key)
            }
        }
    ]
}
