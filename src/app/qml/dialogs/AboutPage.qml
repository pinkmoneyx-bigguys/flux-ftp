import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import FluxFtp

// Which Flux FTP this is, whether there is a newer one, and who and what is behind it.
// `shown` draws the logo's wave once.
ColumnLayout {
    id: root

    property bool shown: false
    signal restartRequested()
    spacing: Theme.sp(4)

    readonly property string step: Updater.state

    component Line: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
    component Fact: RowLayout {
        id: fact
        property string label
        property string value
        Layout.fillWidth: true
        spacing: Theme.sp(3)
        Label { Layout.preferredWidth: 120; Layout.alignment: Qt.AlignTop; text: fact.label; color: Theme.textDim }
        Label { Layout.fillWidth: true; text: fact.value; wrapMode: Text.Wrap }
    }
    component Link: UiButton {
        property string url
        variant: "outline"
        onClicked: Qt.openUrlExternally(url)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(4)
        Rectangle {
            id: logo
            property real drawn: 1
            implicitWidth: 56
            implicitHeight: 56
            radius: 14
            color: Theme.primary
            NumberAnimation { id: draw; target: logo; property: "drawn"; from: 0; to: 1; duration: 900; easing.type: Easing.InOutCubic }
            Connections {
                target: root
                function onShownChanged() { if (root.shown && !Theme.reducedMotion) draw.restart() }
            }
            Shape {
                x: 7
                y: 7
                width: 24
                height: 24
                scale: 42 / 24
                transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Theme.primaryText
                    strokeWidth: 2.1
                    fillColor: Theme.primaryText
                    PathSvg { path: "M3 12a1.25 1.25 0 1 0 2.5 0a1.25 1.25 0 1 0-2.5 0zM18.5 12a1.25 1.25 0 1 0 2.5 0a1.25 1.25 0 1 0-2.5 0z" }
                }
                ShapePath {
                    strokeColor: Theme.primaryText
                    strokeWidth: 2.1
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    strokeStyle: ShapePath.DashLine
                    // a dash as long as the wave, moved in from its end
                    dashPattern: [11, 11]
                    dashOffset: 11 * (1 - logo.drawn)
                    PathSvg { path: "M5.5 12C7.6 12 7.4 7.5 9.1 7.5C11.2 7.5 12.8 16.5 14.9 16.5C16.6 16.5 16.4 12 18.5 12" }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            RowLayout {
                spacing: 6
                Label { text: "Flux"; font.pixelSize: 20; font.weight: Font.DemiBold }
                Label { text: "FTP"; font.pixelSize: 20; font.weight: Font.Light }
                Label { objectName: "aboutVersion"; Layout.leftMargin: 4; Layout.alignment: Qt.AlignBaseline; text: qsTr("Version %1").arg(Qt.application.version); color: Theme.textDim }
            }
            Label { Layout.fillWidth: true; text: qsTr("An FTP and SFTP client that shows you every file crossing over."); color: Theme.textDim; wrapMode: Text.Wrap }
        }
    }

    Line {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(2)
        SettingLine {
            objectName: "updateLine"
            label: root.step === "checking" ? qsTr("Looking for a newer version…")
                 : root.step === "upToDate" ? qsTr("This is the latest version")
                 : root.step === "available" ? qsTr("Version %1 is available").arg(Updater.version)
                 : root.step === "downloading" ? qsTr("Downloading version %1").arg(Updater.version)
                 : root.step === "ready" ? qsTr("Version %1 is ready to be installed").arg(Updater.version)
                 : root.step === "error" ? qsTr("The check did not work out")
                 : qsTr("Updates")
            hint: Updater.error !== "" ? Updater.error
                : root.step === "ready" ? qsTr("Flux FTP closes, is updated and opens again. The queue is kept.")
                : !isNaN(Updater.checked.getTime()) ? qsTr("Last checked: %1").arg(Languages.date(Updater.checked.getTime()))
                : ""
            UiButton { objectName: "updateNews"; visible: root.step === "available"; variant: "outline"; text: qsTr("What is new"); onClicked: Qt.openUrlExternally(Updater.repositoryUrl + "/releases/latest") }
            UiButton {
                objectName: "updateCheck"
                visible: ["idle", "checking", "upToDate", "error"].includes(root.step)
                enabled: root.step !== "checking"
                variant: "outline"
                text: qsTr("Check now")
                onClicked: Updater.check()
            }
            UiButton {
                objectName: "updateGet"
                visible: root.step === "available"
                iconPath: Icons.download
                text: Updater.canInstall ? qsTr("Update") : qsTr("Download")
                onClicked: Updater.canInstall ? Updater.download() : Qt.openUrlExternally(Updater.repositoryUrl + "/releases/latest")
            }
            UiButton { objectName: "updateCancel"; visible: root.step === "downloading"; variant: "outline"; text: qsTr("Cancel"); onClicked: Updater.cancel() }
            UiButton { objectName: "updateRestart"; visible: root.step === "ready"; text: qsTr("Restart and update"); onClicked: root.restartRequested() }
        }
        UiProgress { visible: root.step === "downloading"; Layout.fillWidth: true; value: Updater.progress; color: Theme.download; active: true }
    }
    SettingLine {
        label: qsTr("Check for updates at every start")
        hint: qsTr("Flux FTP asks GitHub for the number of the latest version. Nothing about you or your servers is sent.")
        UiSwitch { objectName: "updateAutomatic"; checked: Updater.automatic; Accessible.name: qsTr("Check for updates at every start"); onToggled: Updater.automatic = checked }
    }

    Line {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(2)
        Fact { objectName: "aboutDeveloper"; label: qsTr("Developer"); value: "pinkmoneyx" }
        Fact { label: qsTr("License"); value: qsTr("GNU GPL 3 or later: free to use, study, change and share") }
        Fact { label: qsTr("Built with"); value: "Qt " + Updater.qtVersion + ", rustls, russh, QWindowKit, Geist, Lucide" }
    }
    Flow {
        Layout.fillWidth: true
        spacing: Theme.sp(2)
        Link { text: "GitHub"; url: Updater.repositoryUrl }
        Link { text: qsTr("Report a problem"); url: Updater.repositoryUrl + "/issues/new/choose" }
        UiButton {
            id: copy
            objectName: "aboutCopy"
            variant: "outline"
            iconPath: copied.running ? Icons.check : Icons.copy
            text: copied.running ? qsTr("Copied") : qsTr("Copy version details")
            onClicked: {
                Desktop.copyText("Flux FTP " + Qt.application.version + "\n" + Updater.system + "\nQt " + Updater.qtVersion + "\n" + Languages.current)
                copied.restart()
            }
            Timer { id: copied; interval: 2000 }
        }
        Link { text: "Flux Torrent"; url: "https://github.com/pinkmoneyx-bigguys/flux-torrent" }
    }
    Item { Layout.fillHeight: true }
}
