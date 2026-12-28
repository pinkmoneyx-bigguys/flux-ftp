import QtQuick
import QtQuick.Layouts
import FluxFtp

// The countdown before the computer goes to sleep or shuts down, as chosen for the end of the queue
UiDialog {
    id: root

    property string action
    property int left: 30
    signal quitRequested()

    preferredWidth: 420
    closePolicy: UiDialog.NoAutoClose
    title: ({ close: qsTr("Flux FTP will quit"), sleep: qsTr("The computer will go to sleep"), hibernate: qsTr("The computer will hibernate"), shutdown: qsTr("The computer will shut down") })[action] ?? ""
    description: qsTr("All transfers are done. Time left: %1").arg(Format.eta(left))

    function start(what) {
        action = what
        left = 30
        open()
        stay.forceActiveFocus(Qt.TabFocusReason)
    }
    function go() {
        const what = action
        Options.afterQueue = ""
        close()
        if (what === "close")
            quitRequested()
        else
            Desktop.power(what)
    }
    Timer { interval: 1000; repeat: true; running: root.visible; onTriggered: if (--root.left <= 0) root.go() }
    UiProgress { Layout.fillWidth: true; value: root.left / 30; color: Theme.warn }

    footerItems: [
        UiButton { id: stay; objectName: "afterStay"; variant: "outline"; text: qsTr("Cancel"); onClicked: { Options.afterQueue = ""; root.close() } },
        UiButton { text: qsTr("Now"); onClicked: root.go() }
    ]
}
