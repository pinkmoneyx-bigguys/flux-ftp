import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Everything about one server
UiDialog {
    id: root

    property var site: Session.blank()
    readonly property bool fresh: site.id === ""
    readonly property bool sftp: protocol.currentKey === "sftp"
    readonly property bool named: auth.currentKey !== "anonymous"
    signal deleteRequested(var site)

    preferredWidth: 560
    title: fresh ? qsTr("New server") : Session.label(site)

    function edit(value) {
        site = value ?? Session.blank()
        tabs.currentKey = "main"
        name.text = site.name
        protocol.currentKey = site.protocol
        host.text = site.host
        port.text = site.port
        security.currentKey = site.security
        auth.currentKey = site.auth
        user.text = site.user
        password.text = ""
        key.text = site.key
        remember.checked = site.remembered
        path.text = site.path
        local.text = site.local
        sync.checked = site.sync
        mode.currentKey = site.mode
        parallel.currentKey = String(site.parallel)
        encoding.currentKey = site.encoding
        offset.text = String(site.offset)
        folder.text = site.folder
        color.current = site.color
        notes.text = site.notes
        problem.text = ""
        open()
        host.field.forceActiveFocus()
    }
    function fail(tab, input, text) {
        tabs.currentKey = tab
        problem.text = text
        input.field.forceActiveFocus()
    }
    function save(connect) {
        const parsed = Session.parseAddress(host.text)
        const number = parsed.port ?? parseInt(port.text)
        if (parsed.host === "")
            return fail("main", host, qsTr("Enter the address of the server"))
        if (!(number > 0 && number < 65536))
            return fail("main", port, qsTr("The port is a number from 1 to 65535"))
        const kind = parsed.protocol ?? protocol.currentKey
        const how = auth.currentKey === "key" || auth.currentKey === "agent" ? (kind === "sftp" ? auth.currentKey : "password") : auth.currentKey
        const who = user.text.trim() || parsed.user || ""
        if (how !== "anonymous" && who === "")
            return fail("main", user, qsTr("Enter the user name"))
        if (how === "key" && key.text.trim() === "")
            return fail("main", key, qsTr("Choose the key file"))
        const secret = how === "anonymous" || how === "agent" ? "" : password.text !== "" ? password.text : parsed.password ?? null
        const value = Object.assign({}, site, {
            name: name.text.trim(), folder: folder.text.trim().replace(/^\/+|\/+$/g, ""), color: color.current, notes: notes.text,
            protocol: kind, host: parsed.host, port: number, user: how === "anonymous" ? "" : who, auth: how, key: key.text.trim(),
            security: parsed.security && parsed.security !== "auto" ? parsed.security : security.currentKey,
            mode: mode.currentKey, encoding: encoding.currentKey, offset: parseInt(offset.text) || 0,
            path: path.text.trim() || parsed.path || "", local: local.text.trim(), sync: sync.checked && path.text.trim() !== "" && local.text.trim() !== "",
            parallel: parseInt(parallel.currentKey), remembered: remember.checked && how !== "ask"
        })
        // the address changed: what was agreed about the old server does not count for the new one
        if (value.host !== site.host || value.port !== site.port || value.protocol !== site.protocol)
            Object.assign(value, { pin: null, plainOk: false, encrypted: false })
        Session.saveSite(value, secret, saved => {
            root.close()
            if (connect)
                Session.open(saved, secret || null)
        })
    }

    UiTabs {
        id: tabs
        currentKey: "main"
        model: [{ key: "main", label: qsTr("Main") }, { key: "folders", label: qsTr("Folders") }, { key: "link", label: qsTr("Connection") }, { key: "list", label: qsTr("In the list") }]
    }

    StackLayout {
        Layout.fillWidth: true
        currentIndex: ["main", "folders", "link", "list"].indexOf(tabs.currentKey)

        ColumnLayout {
            spacing: Theme.sp(3)
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.sp(3)
                Field {
                    label: qsTr("Protocol")
                    UiSelect {
                        id: protocol
                        objectName: "siteProtocol"
                        Layout.fillWidth: true
                        text: parent.parent.label
                        model: [{ key: "ftp", label: "FTP, FTPS" }, { key: "sftp", label: "SFTP (SSH)" }]
                        onActivated: key => { if (["21", "22", "990"].includes(port.text)) port.text = key === "sftp" ? "22" : security.currentKey === "implicit" ? "990" : "21" }
                    }
                }
                Field {
                    label: qsTr("Encryption")
                    visible: !root.sftp
                    UiSelect {
                        id: security
                        Layout.fillWidth: true
                        text: parent.parent.label
                        model: Format.securityModes
                        onActivated: key => { if (key === "implicit" && port.text === "21") port.text = "990"; else if (key !== "implicit" && port.text === "990") port.text = "21" }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.sp(3)
                Field { label: qsTr("Address"); UiInput { id: host; objectName: "siteHost"; Layout.fillWidth: true; placeholderText: root.sftp ? "example.com" : "ftp.example.com"; onAccepted: root.save(true) } }
                Field { label: qsTr("Port"); Layout.fillWidth: false; UiInput { id: port; objectName: "sitePort"; Layout.preferredWidth: 84; clearable: false; field.validator: IntValidator { bottom: 1; top: 65535 } } }
            }
            Field {
                label: qsTr("Sign in with")
                UiSelect {
                    id: auth
                    objectName: "siteAuth"
                    Layout.fillWidth: true
                    text: parent.parent.label
                    model: [{ key: "password", label: qsTr("Name and password") }, { key: "ask", label: qsTr("Ask for the password every time") }].concat(root.sftp
                        ? [{ key: "key", label: qsTr("Key file") }, { key: "agent", label: qsTr("SSH agent or Pageant") }] : [{ key: "anonymous", label: qsTr("Anonymous") }])
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: root.named
                spacing: Theme.sp(3)
                Field { label: qsTr("User name"); UiInput { id: user; objectName: "siteUser"; Layout.fillWidth: true; onAccepted: root.save(true) } }
                Field {
                    visible: auth.currentKey === "password" || auth.currentKey === "key"
                    label: auth.currentKey === "key" ? qsTr("Passphrase of the key") : qsTr("Password")
                    UiInput { id: password; objectName: "sitePassword"; Layout.fillWidth: true; field.echoMode: TextInput.Password; placeholderText: !root.fresh && root.site.remembered ? qsTr("saved") : ""; onAccepted: root.save(true) }
                }
            }
            Field {
                visible: auth.currentKey === "key"
                label: qsTr("Key file")
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    UiInput { id: key; Layout.fillWidth: true; placeholderText: "C:\\Users\\…\\.ssh\\id_ed25519" }
                    UiButton { variant: "outline"; text: qsTr("Browse…"); onClicked: { const f = Desktop.pickFile(root.parent.Window.window, qsTr("Choose the key file"), qsTr("Private keys") + "|*.*", key.text); if (f !== "") key.text = f } }
                }
            }
            CheckLine { id: remember; visible: auth.currentKey === "password" || auth.currentKey === "key"; text: qsTr("Remember the password in Windows") }
            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            spacing: Theme.sp(3)
            Field { label: qsTr("Open this folder on the server"); UiInput { id: path; objectName: "sitePath"; Layout.fillWidth: true; placeholderText: "/" } }
            Field {
                label: qsTr("Open this folder on this computer")
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    UiInput { id: local; Layout.fillWidth: true; placeholderText: qsTr("stay in the current one") }
                    UiButton { variant: "outline"; text: qsTr("Browse…"); onClicked: { const f = Desktop.pickFolder(root.parent.Window.window, qsTr("Choose a folder"), local.text); if (f !== "") local.text = f } }
                }
            }
            CheckLine { id: sync; enabled: path.text.trim() !== "" && local.text.trim() !== ""; opacity: enabled ? 1 : 0.5; text: qsTr("Open folders on both sides together, starting from these two") }
            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            spacing: Theme.sp(3)
            Field {
                visible: !root.sftp
                label: qsTr("Data connections")
                UiSelect { id: mode; Layout.fillWidth: true; text: parent.parent.label; model: [{ key: "auto", label: qsTr("As in the settings") }, { key: "passive", label: qsTr("Passive") }, { key: "active", label: qsTr("Active") }] }
            }
            Field {
                visible: !root.sftp
                label: qsTr("Encoding of file names")
                UiSelect {
                    id: encoding
                    Layout.fillWidth: true
                    text: parent.parent.label
                    model: [{ key: "", label: qsTr("Find out automatically") }, { key: "utf-8", label: "UTF-8" }, { key: "windows-1251", label: "Windows-1251" }, { key: "koi8-r", label: "KOI8-R" }, { key: "windows-1252", label: "Windows-1252" },
                            { key: "windows-1250", label: "Windows-1250" }, { key: "gbk", label: "GBK" }, { key: "big5", label: "Big5" }, { key: "shift_jis", label: "Shift JIS" }, { key: "euc-kr", label: "EUC-KR" }]
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.sp(3)
                Field { label: qsTr("Files at once"); UiSelect { id: parallel; Layout.fillWidth: true; text: parent.parent.label; model: ["1", "2", "3", "4", "5", "6", "8", "10", "12", "16"].map(n => ({ key: n, label: n })) } }
                Field { label: qsTr("Shift file times, minutes"); UiInput { id: offset; Layout.fillWidth: true; clearable: false; field.validator: IntValidator { bottom: -1440; top: 1440 } } }
            }
            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            spacing: Theme.sp(3)
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.sp(3)
                Field { label: qsTr("Name"); UiInput { id: name; objectName: "siteName"; Layout.fillWidth: true; placeholderText: host.text } }
                Field { label: qsTr("Folder"); UiInput { id: folder; objectName: "siteFolder"; Layout.fillWidth: true; placeholderText: qsTr("none") } }
            }
            Field {
                label: qsTr("Color")
                Row {
                    id: color
                    property string current
                    spacing: 8
                    Repeater {
                        model: Format.siteColors
                        AbstractButton {
                            id: dot
                            required property string modelData
                            readonly property bool on: color.current === modelData
                            implicitWidth: 26
                            implicitHeight: 26
                            hoverEnabled: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData === "" ? qsTr("No color") : modelData
                            Accessible.checked: on
                            onClicked: color.current = modelData
                            background: Rectangle { radius: 13; color: "transparent"; border.width: dot.on || dot.visualFocus ? 2 : 0; border.color: dot.visualFocus ? Theme.ring : Theme.text }
                            contentItem: Item {
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: dot.modelData === "" ? "transparent" : Format.siteColor(dot.modelData)
                                    border.width: dot.modelData === "" ? 1.5 : 0
                                    border.color: Theme.textDim
                                    scale: dot.hovered ? 1.12 : 1
                                    Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }
                }
            }
            Field { label: qsTr("Notes"); UiArea { id: notes; Layout.fillWidth: true; Layout.preferredHeight: 110 } }
            Item { Layout.fillHeight: true }
        }
    }
    Label { id: problem; objectName: "siteProblem"; visible: text !== ""; Layout.fillWidth: true; color: Theme.error; wrapMode: Text.Wrap }

    footerLeftItems: UiButton { visible: !root.fresh; variant: "ghost"; iconPath: Icons.trash; text: qsTr("Delete"); onClicked: { root.close(); root.deleteRequested(root.site) } }
    footerItems: [
        UiButton { objectName: "siteSave"; variant: "outline"; text: qsTr("Save"); onClicked: root.save(false) },
        UiButton { objectName: "siteConnect"; text: qsTr("Connect"); onClicked: root.save(true) }
    ]
}
