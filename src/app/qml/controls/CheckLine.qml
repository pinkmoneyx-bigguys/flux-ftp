import QtQuick
import QtQuick.Layouts
import FluxFtp

// A check box with its label; a click on the label counts too
RowLayout {
    id: root
    property string text
    property alias checked: box.checked
    property alias box: box
    signal toggled()
    Layout.fillWidth: true
    spacing: 8
    UiCheckBox { id: box; Accessible.name: root.text; onToggled: root.toggled() }
    Label {
        Layout.fillWidth: true
        text: root.text
        color: Theme.textDim
        wrapMode: Text.Wrap
        TapHandler { onTapped: { box.toggle(); root.toggled() } }
    }
}
