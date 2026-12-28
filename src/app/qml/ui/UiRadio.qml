import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// shadcn RadioGroup item as a whole row: a circle, a label and a line of explanation under it
AbstractButton {
    id: root

    property string hint
    property string badge

    implicitHeight: Math.max(36, texts.implicitHeight + 16)
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: text
    Accessible.description: hint
    Accessible.checked: checked
    Accessible.onPressAction: root.clicked()

    background: Rectangle {
        radius: Theme.radiusCtl
        color: root.checked ? Theme.overlay(0.06) : root.hovered ? Theme.overlay(0.035) : Theme.overlay(0)
        border.width: root.visualFocus ? 2 : 1
        border.color: root.visualFocus ? Theme.ring : root.checked ? Theme.input : Theme.alpha(Theme.input, 0)
        Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
    }
    contentItem: Item {
        Rectangle {
            x: 11
            y: 10
            width: 16
            height: 16
            radius: 8
            color: Theme.inputFill
            border.width: 1
            border.color: root.checked ? Theme.primary : Theme.input
            Rectangle {
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: Theme.primary
                opacity: root.checked ? 1 : 0
                scale: root.checked ? 1 : 0.6
                Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
                Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic } }
            }
        }
        ColumnLayout {
            id: texts
            x: 38
            y: 8
            width: parent.width - x - 12
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label { Layout.fillWidth: true; text: root.text; font.weight: Font.Medium; wrapMode: Text.Wrap }
                Label { visible: root.badge !== ""; text: root.badge; color: Theme.textDim; font.pixelSize: Theme.textXs }
            }
            Label { visible: root.hint !== ""; Layout.fillWidth: true; text: root.hint; color: Theme.textDim; font.pixelSize: Theme.textXs; wrapMode: Text.Wrap }
        }
    }
}
