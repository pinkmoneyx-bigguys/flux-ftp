import QtQuick
import QtQuick.Controls.Basic
import FluxFtp

// The path in pieces. When it does not fit, the last folders show and the start fades out under a soft edge.
// A click on the empty part or Ctrl+L lets one type the path.
Item {
    id: root

    required property FilePane pane
    property string rootIcon
    property string rootName
    readonly property bool editing: editor.visible
    signal done()

    implicitHeight: 30

    function edit() {
        editor.text = pane.path
        editor.visible = true
        editor.forceActiveFocus()
        editor.selectAll()
    }

    Flickable {
        id: flick
        anchors.fill: parent
        visible: !root.editing
        contentWidth: Math.max(width, row.width)
        contentHeight: height
        interactive: false
        clip: true
        contentX: Math.max(0, row.width - width)
        Behavior on contentX { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutCubic } }

        MouseArea {
            width: flick.contentWidth
            height: parent.height
            cursorShape: Qt.IBeamCursor
            onClicked: root.edit()
        }
        Row {
            id: row
            height: parent.height

            Repeater {
                model: root.pane.crumbs
                Row {
                    id: crumb
                    required property var modelData
                    required property int index
                    readonly property bool last: index === root.pane.crumbs.length - 1
                    height: row.height

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: crumb.index > 0
                        path: Icons.chevronRight
                        size: 11
                        strokeWidth: 2.2
                        color: Theme.textFaint
                    }
                    AbstractButton {
                        id: piece
                        anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        leftPadding: 6
                        rightPadding: 6
                        hoverEnabled: true
                        focusPolicy: Qt.NoFocus
                        text: crumb.modelData.text !== "" ? crumb.modelData.text : root.rootName
                        onClicked: crumb.last ? root.edit() : root.pane.open(crumb.modelData.path)
                        background: Rectangle {
                            radius: Theme.radiusSmall
                            color: Theme.overlay(piece.hovered ? 0.08 : 0)
                            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
                        }
                        contentItem: Row {
                            spacing: 6
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: crumb.index === 0
                                path: root.rootIcon
                                size: 14
                                strokeWidth: 1.9
                                color: Theme.textDim
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                // the root is only an icon when a path follows it
                                visible: crumb.index > 0 || crumb.last
                                textFormat: Text.PlainText
                                text: piece.text
                                color: crumb.last ? Theme.text : Theme.textDim
                                font.family: Theme.fontText
                                font.pixelSize: Theme.textSm
                                font.weight: crumb.last ? Font.Medium : Font.Normal
                            }
                        }
                    }
                }
            }
        }
        // the start of a long path dissolves
        Rectangle {
            x: flick.contentX
            width: 28
            height: parent.height
            visible: flick.contentX > 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.background }
                GradientStop { position: 1; color: Theme.alpha(Theme.background, 0) }
            }
        }
    }

    TextField {
        id: editor
        visible: false
        anchors.fill: parent
        leftPadding: 8
        rightPadding: 8
        color: Theme.text
        selectionColor: Theme.selection
        selectedTextColor: Theme.text
        font.family: Theme.fontText
        font.pixelSize: Theme.textSm
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            radius: Theme.radiusSmall
            color: Theme.inputFill
            border.width: 1
            border.color: Theme.ring
        }
        Accessible.name: qsTr("Path")
        onAccepted: {
            const p = root.pane.cleanPath(text)
            visible = false
            root.done()
            root.pane.open(p)
        }
        Keys.onEscapePressed: { visible = false; root.done() }
        onActiveFocusChanged: if (!activeFocus) visible = false
    }
}
