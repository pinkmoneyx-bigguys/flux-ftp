import QtQuick
import QtQuick.Controls.Basic
import FluxFtp

// An icon button of a pane or the title bar, with a tooltip
AbstractButton {
    id: root

    property string iconPath
    property string tip: text
    property string placement: "bottom"
    property color ink: hovered ? Theme.text : Theme.textDim
    property real iconSize: 15

    implicitWidth: 28
    implicitHeight: 28
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    opacity: enabled ? 1 : 0.35
    scale: pressed && !Theme.reducedMotion ? 0.94 : 1
    Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durPress; easing.type: Easing.OutCubic } }

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: root.clicked()

    background: Rectangle {
        radius: Theme.radiusSmall
        color: Theme.overlay(root.checked ? 0.1 : root.pressed ? 0.12 : root.hovered ? 0.08 : 0)
        Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
    }
    contentItem: Item {
        Icon {
            anchors.centerIn: parent
            path: root.iconPath
            size: root.iconSize
            strokeWidth: 1.9
            color: root.checked ? Theme.text : root.ink
            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
        }
    }
    UiTooltip { text: root.tip; placement: root.placement; shown: root.hovered && root.enabled }
}
