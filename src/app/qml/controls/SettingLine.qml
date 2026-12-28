import QtQuick
import QtQuick.Layouts
import FluxFtp

// A line of the settings: a name and an explanation on the left, the control on the right
RowLayout {
    id: line
    property string label
    property string hint
    default property alias control: holder.data
    Layout.fillWidth: true
    spacing: Theme.sp(4)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2
        Label { Layout.fillWidth: true; text: line.label; font.weight: Font.Medium; wrapMode: Text.Wrap }
        Label { visible: line.hint !== ""; Layout.fillWidth: true; text: line.hint; color: Theme.textDim; font.pixelSize: Theme.textXs; wrapMode: Text.Wrap }
    }
    RowLayout { id: holder; spacing: 8 }
}
