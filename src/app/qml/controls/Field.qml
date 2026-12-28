import QtQuick
import QtQuick.Layouts
import FluxFtp

// A label over a control
ColumnLayout {
    property string label
    default property alias control: holder.data
    Layout.fillWidth: true
    Layout.preferredWidth: Layout.fillWidth ? 1 : -1
    spacing: 6
    Label { Layout.fillWidth: true; text: parent.label; font.weight: Font.Medium; elide: Text.ElideRight }
    ColumnLayout { id: holder; Layout.fillWidth: true; spacing: 6 }
}
