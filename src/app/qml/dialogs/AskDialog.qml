import QtQuick
import QtQuick.Layouts
import FluxFtp

// Вопрос с кнопками. actions: [{key, text, variant}]; ответ — answered(key), "" — отмена.
UiDialog {
    id: root

    property var actions: []
    property var lines: []       // имена или [{name, message}] списком
    property string cancelText: "Отмена"
    property var _answer: null

    preferredWidth: 460

    function ask(options, answer) {
        title = options.title
        description = options.text ?? ""
        lines = options.lines ?? []
        actions = options.actions
        cancelText = options.cancel ?? "Отмена"
        _answer = answer
        open()
        cancel.forceActiveFocus(Qt.TabFocusReason)
    }
    function reply(key) {
        const f = _answer
        _answer = null
        close()
        if (f)
            f(key)
    }
    onClosed: if (_answer) reply("")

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
                Text {
                    width: parent.width - 8
                    text: entry.modelData.name ?? entry.modelData
                    color: Theme.text
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textSm
                    elide: Text.ElideMiddle
                }
                Text {
                    visible: entry.modelData.message !== undefined
                    width: parent.width - 8
                    text: entry.modelData.message ?? ""
                    color: Theme.textDim
                    font.family: Theme.fontText
                    font.pixelSize: Theme.textXs
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    footerItems: [
        UiButton { id: cancel; objectName: "answer_cancel"; variant: "outline"; text: root.cancelText; onClicked: root.reply("") },
        Repeater {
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
