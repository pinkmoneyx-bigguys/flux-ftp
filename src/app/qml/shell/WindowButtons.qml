import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Minimize / maximize / close as Windows draws them: flat 46 px buttons filling the strip height, close
// turning red. Glass look: frosted capsules. The window hands them to QWindowKit as system buttons.
RowLayout {
    id: root

    property bool showMinimize: true
    property bool showMaximize: true
    readonly property alias minimizeButton: minBtn
    readonly property alias maximizeButton: maxBtn
    readonly property alias closeButton: closeBtn

    spacing: Theme.glass ? Theme.sp(1) : 0

    component WindowButton: AbstractButton {
        id: wb

        property string iconPath
        property bool danger: false
        readonly property bool _hot: danger && (hovered || pressed)

        implicitWidth: Theme.glass ? 34 : 46
        implicitHeight: Theme.glass ? 32 : root.height
        Layout.fillHeight: !Theme.glass
        // like native caption buttons: not in the Tab order
        focusPolicy: Qt.NoFocus
        hoverEnabled: true

        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: wb.clicked()

        background: Rectangle {
            radius: Theme.glass ? height / 2 : 0
            color: wb._hot ? (Theme.glass ? Qt.rgba(232 / 255, 72 / 255, 85 / 255, 0.9) : "#C42B1C")
                           : Theme.overlay(wb.pressed ? (Theme.glass ? 0.12 : 0.06) : wb.hovered ? 0.08 : 0)
            Behavior on color {
                enabled: !Theme.reducedMotion
                ColorAnimation { duration: Theme.durFast }
            }
        }
        contentItem: Item {
            Icon {
                anchors.centerIn: parent
                path: wb.iconPath
                size: 10
                strokeWidth: Theme.glass ? 3.12 : 2.4
                color: wb._hot ? "#FFFFFF" : Theme.glass ? Theme.overlay(0.86) : Theme.text
            }
        }
    }

    WindowButton {
        id: minBtn
        visible: root.showMinimize
        text: qsTr("Minimize")
        iconPath: Icons.minimize
        onClicked: root.Window.window.showMinimized()
    }
    WindowButton {
        id: maxBtn
        visible: root.showMaximize
        readonly property bool maximized: root.Window.window && root.Window.window.visibility === Window.Maximized
        text: maximized ? qsTr("Restore") : qsTr("Maximize")
        iconPath: Icons.maximize
        onClicked: maximized ? root.Window.window.showNormal() : root.Window.window.showMaximized()
    }
    WindowButton {
        id: closeBtn
        text: qsTr("Close")
        iconPath: Icons.close
        danger: true
        onClicked: root.Window.window.close()
    }
}
