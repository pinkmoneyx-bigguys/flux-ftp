import QtQuick
import QtQuick.Controls.Basic
import FluxFtp

// shadcn Textarea
Surface {
    id: root

    property alias text: area.text
    property alias placeholderText: area.placeholderText
    property alias area: area

    kind: "field"
    focused: area.activeFocus
    radius: Theme.radiusCtl
    implicitWidth: 240
    implicitHeight: 84

    ScrollView {
        anchors.fill: parent
        anchors.margins: 4
        TextArea {
            id: area
            padding: 6
            background: null
            color: Theme.text
            textFormat: TextEdit.PlainText
            selectionColor: Theme.selection
            selectedTextColor: Theme.text
            placeholderTextColor: Theme.textDim
            font.family: Theme.fontText
            font.pixelSize: Theme.textSm
            wrapMode: TextEdit.Wrap
            KeyNavigation.priority: KeyNavigation.BeforeItem
            KeyNavigation.tab: nextItemInFocusChain()
            Accessible.name: placeholderText
        }
    }
}
