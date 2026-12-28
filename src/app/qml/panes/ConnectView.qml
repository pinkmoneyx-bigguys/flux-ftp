import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// The right half while there is no server: the form for a quick connection. While connecting, the channel
// draws its line towards the server stage by stage.
Item {
    id: root

    readonly property bool connecting: Session.status === "connecting"
    // a server of the list whose password is missing
    readonly property var asked: Session.form ? Session.form.site : null

    property string filezilla
    signal importRequested(string path)
    Component.onCompleted: Core.call("filezilla_find", {}, path => filezilla = path ?? "")

    function focusForm() { asked ? password.field.forceActiveFocus() : address.field.forceActiveFocus() }
    function fill(url) {
        address.text = url
        address.field.forceActiveFocus()
    }
    function submit() {
        if (asked) {
            const site = Object.assign({}, asked, { remembered: remember.checked })
            const secret = password.text
            Session.saveSite(site, secret, saved => Session.current.connectTo(saved, secret))
            password.text = ""
            return
        }
        const parsed = Session.parseAddress(address.text)
        if (parsed.host === "") {
            address.field.forceActiveFocus()
            return
        }
        const name = user.text.trim() || parsed.user || ""
        const secret = password.text || parsed.password || ""
        const protocol = parsed.protocol ?? kind.protocol
        const port = parsed.port ?? kind.port
        // the same server does not go into the list twice
        const same = Session.sites.find(s => s.host === parsed.host && s.port === port && s.user === name && s.protocol === protocol)
        const site = Object.assign(Session.blank(), same ?? {}, {
            host: parsed.host, port, user: name, protocol, remembered: remember.checked,
            security: parsed.security && parsed.security !== "auto" ? parsed.security : kind.security
        })
        if (!same)
            site.auth = name === "" ? "anonymous" : "password"
        if (parsed.path)
            site.path = parsed.path
        Session.saveSite(site, secret !== "" ? secret : null, saved => {
            Session.current.connectTo(saved, secret !== "" || name === "" ? secret : null)
            address.text = user.text = password.text = ""
        })
    }

    Connections {
        target: Session
        function onFormChanged() {
            if (Session.form) {
                password.text = ""
                Qt.callLater(root.focusForm)
                if (Session.form.message !== "" && !Theme.reducedMotion)
                    shake.restart()
            }
        }
    }

    // --- The form --------------------------------------------------------------------------------
    ColumnLayout {
        id: form
        width: Math.min(340, root.width - 48)
        anchors.centerIn: parent
        spacing: Theme.sp(3)
        opacity: root.connecting ? 0 : 1
        scale: root.connecting ? 0.98 : 1
        visible: opacity > 0
        enabled: !root.connecting
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
        Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed; easing.type: Easing.OutCubic } }
        transform: Translate { id: jolt }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: jolt; property: "x"; to: -7; duration: 60; easing.type: Easing.OutQuad }
            NumberAnimation { target: jolt; property: "x"; to: 6; duration: 80 }
            NumberAnimation { target: jolt; property: "x"; to: -3; duration: 70 }
            NumberAnimation { target: jolt; property: "x"; to: 0; duration: 80; easing.type: Easing.OutQuad }
        }

        ChannelNode { Layout.alignment: Qt.AlignHCenter; side: 44; iconPath: Icons.server }
        Label {
            Layout.fillWidth: true
            text: root.asked ? qsTr("Password for “%1”").arg(Session.label(root.asked)) : qsTr("Connect to a server")
            font.pixelSize: 16
            font.weight: Font.Medium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        Rectangle {
            readonly property string message: Session.form ? Session.form.message : Session.error
            visible: message !== ""
            Layout.fillWidth: true
            implicitHeight: errorText.implicitHeight + 18
            radius: Theme.radiusCtl
            color: Theme.alpha(Theme.error, 0.1)
            border.width: 1
            border.color: Theme.alpha(Theme.error, 0.25)
            Icon { x: 11; y: 10; path: Icons.alert; size: 15; strokeWidth: 1.9; color: Theme.error }
            Label {
                id: errorText
                x: 34
                y: 9
                width: parent.width - 44
                text: parent.message
                wrapMode: Text.Wrap
            }
        }
        UiButton {
            visible: Session.error !== "" && Session.site !== null && !root.asked
            Layout.fillWidth: true
            text: qsTr("Try “%1” again").arg(Session.siteName)
            iconPath: Icons.refresh
            onClicked: Session.current.connectTo(Session.site, null)
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: Theme.sp(2)
            UiInput {
                id: address
                objectName: "connectAddress"
                visible: !root.asked
                Layout.fillWidth: true
                iconPath: Icons.server
                placeholderText: qsTr("Address, or a link such as sftp://…")
                onAccepted: user.field.forceActiveFocus()
            }
            UiInput {
                id: user
                objectName: "connectUser"
                visible: !root.asked
                Layout.fillWidth: true
                iconPath: Icons.pencil
                placeholderText: qsTr("User name (empty: anonymous)")
                onAccepted: password.field.forceActiveFocus()
            }
            UiInput {
                id: password
                objectName: "connectPassword"
                Layout.fillWidth: true
                iconPath: Icons.key
                placeholderText: root.asked && root.asked.auth === "key" ? qsTr("Passphrase of the key") : qsTr("Password")
                field.echoMode: TextInput.Password
                onAccepted: root.submit()
            }
            UiSelect {
                id: kind
                objectName: "connectKind"
                readonly property string protocol: currentKey === "sftp" ? "sftp" : "ftp"
                readonly property string security: currentKey === "sftp" ? "auto" : currentKey
                readonly property int port: currentKey === "sftp" ? 22 : currentKey === "implicit" ? 990 : 21
                visible: !root.asked
                Layout.fillWidth: true
                iconPath: Icons.lock
                text: qsTr("Protocol")
                currentKey: "auto"
                model: [{ key: "auto", label: qsTr("FTP, encrypted if the server can") }, { key: "sftp", label: qsTr("SFTP (over SSH)") }].concat(Format.securityModes.slice(1))
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            UiCheckBox { id: remember; checked: true; Accessible.name: qsTr("Remember the password in Windows") }
            Label {
                Layout.fillWidth: true
                text: qsTr("Remember the password in Windows")
                color: Theme.textDim
                TapHandler { onTapped: remember.toggle() }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.sp(2)
            UiButton { visible: root.asked !== null; variant: "outline"; text: qsTr("Another server"); onClicked: { Session.current.form = null; Session.current.error = "" } }
            UiButton {
                objectName: "connectButton"
                Layout.fillWidth: true
                variant: Session.error !== "" && !root.asked ? "outline" : "default"
                text: qsTr("Connect")
                enabled: root.asked !== null || address.text.trim() !== ""
                onClicked: root.submit()
            }
        }
        // the first start of someone who comes from FileZilla
        UiButton {
            objectName: "importOffer"
            visible: root.filezilla !== "" && Session.sitesLoaded && Session.sites.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Theme.sp(2)
            variant: "ghost"
            iconPath: Icons.download
            text: qsTr("Bring my servers over from FileZilla")
            onClicked: root.importRequested(root.filezilla)
        }
    }

    // --- Connecting ------------------------------------------------------------------------------
    Item {
        id: progress
        anchors.centerIn: parent
        width: Math.min(360, root.width - 48)
        height: 170
        opacity: root.connecting ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed } }

        readonly property var stages: ({ tcp: 0.3, tls: 0.56, auth: 0.8, ready: 1 })
        readonly property var words: ({ tcp: qsTr("Looking for the server"), tls: qsTr("Turning on encryption"), auth: qsTr("Signing in"), ready: qsTr("Connected") })
        property real reach: root.connecting ? stages[Session.phase] ?? 0.3 : 0
        property real shownReach: reach
        Behavior on shownReach {
            enabled: !Theme.reducedMotion && root.connecting
            NumberAnimation { duration: Session.phase === "ready" ? 320 : 700; easing.type: Easing.OutCubic }
        }

        FlowLane {
            id: probe
            info: ({ active: root.connecting ? 1 : 0, progress: progress.shownReach, speed: 1.6e6 })
        }
        FrameAnimation {
            running: progress.visible && !Theme.reducedMotion
            onTriggered: { probe.tick(frameTime); probe.head = progress.shownReach }
        }

        ChannelNode { id: here; side: 44; iconPath: Icons.monitor; lit: true; tint: Theme.text }
        ChannelNode {
            id: there
            anchors.right: parent.right
            side: 44
            iconPath: Session.phase === "auth" ? Icons.key : Session.phase === "tls" ? Icons.lock : Icons.server
            lit: Session.phase === "ready"
            tint: Theme.success
            onLitChanged: if (lit) pulse(Theme.success)
        }
        ChannelLine {
            anchors.left: here.right
            anchors.right: there.left
            anchors.margins: 12
            anchors.verticalCenter: here.verticalCenter
            height: 44
            drawn: progress.shownReach
            upLane: probe
            upColor: Session.phase === "ready" ? Theme.success : Theme.text
            Behavior on upColor { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durMed } }
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 66
            spacing: 5
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: progress.words[Session.phase] ?? ""
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Session.site ? Session.site.host : ""
                color: Theme.textDim
            }
        }
        UiButton {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            variant: "outline"
            text: qsTr("Cancel")
            opacity: Session.phase === "ready" ? 0 : 1
            onClicked: Session.current.disconnect()
        }
    }
}
