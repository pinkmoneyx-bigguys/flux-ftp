import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

UiDialog {
    id: root

    property string page: "look"
    readonly property var v: Options.values
    title: qsTr("Settings")
    preferredWidth: 740
    function show(name) {
        page = name ?? "look"
        proxyPassword.text = ""
        open()
    }
    onClosed: masks.commit()
    // the update is downloaded and goes in once the program has quit
    signal restartRequested()

    component NumberField: UiInput {
        property string option
        property int from: 0
        property int to: 1000
        implicitWidth: 92
        clearable: false
        text: String(root.v[option])
        field.horizontalAlignment: TextInput.AlignRight
        field.validator: IntValidator { bottom: from; top: to }
        field.onEditingFinished: Options.set(option, Math.max(from, Math.min(to, parseInt(text) || 0)))
    }
    component TextLine: UiInput {
        property string option
        implicitWidth: 210
        text: root.v[option]
        field.onEditingFinished: Options.set(option, text.trim())
    }
    component Choice: UiSelect {
        property string option
        implicitWidth: 230
        text: parent.parent.label
        currentKey: root.v[option]
        onActivated: key => Options.set(option, key)
    }
    component Toggle: UiSwitch {
        property string option
        checked: root.v[option]
        Accessible.name: parent.parent.label
        onToggled: Options.set(option, checked)
    }
    component Page: ColumnLayout { spacing: Theme.sp(4); Layout.fillWidth: true }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(6)

        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 160
            Layout.maximumWidth: 160
            spacing: 2
            Repeater {
                model: [{ key: "look", label: qsTr("Appearance"), icon: Icons.monitor }, { key: "transfers", label: qsTr("Transfers"), icon: Icons.swap }, { key: "files", label: qsTr("Files"), icon: Icons.docText },
                        { key: "filters", label: qsTr("Leave out"), icon: Icons.filter }, { key: "network", label: qsTr("Connection"), icon: Icons.server }, { key: "about", label: qsTr("About"), icon: Icons.info }]
                AbstractButton {
                    id: nav
                    required property var modelData
                    readonly property bool current: root.page === modelData.key
                    objectName: "page_" + modelData.key
                    Layout.fillWidth: true
                    implicitHeight: 32
                    hoverEnabled: true
                    text: modelData.label
                    onClicked: { nav.forceActiveFocus(Qt.MouseFocusReason); root.page = modelData.key }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: text
                    Accessible.selected: current
                    background: Rectangle {
                        radius: Theme.radiusRow
                        color: nav.current ? Theme.selected : nav.hovered ? Theme.hover : Theme.alpha(Theme.hover, 0)
                        border.width: nav.visualFocus ? 2 : 0
                        border.color: Theme.ring
                    }
                    contentItem: Item {
                        Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; path: nav.modelData.icon; size: 15; strokeWidth: 1.8; color: nav.current ? Theme.text : Theme.textDim }
                        Label { x: 32; width: parent.width - x - 6; anchors.verticalCenter: parent.verticalCenter; text: nav.text; color: nav.current ? Theme.text : Theme.textDim; font.weight: nav.current ? Font.Medium : Font.Normal; elide: Text.ElideRight }
                    }
                }
            }
        }

        // every page takes the height of the tallest one, so the window does not jump between them
        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(pages.implicitHeight, (root.parent ? root.parent.height : 700) - 230)
            contentHeight: pages.implicitHeight
            clip: contentHeight > height
            interactive: false
            SmoothWheel { step: 90 }
            ScrollBar.vertical: ScrollBar { policy: scroll.contentHeight > scroll.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff; width: 10 }

            StackLayout {
                id: pages
                width: scroll.width - 12
                currentIndex: ["look", "transfers", "files", "filters", "network", "about"].indexOf(root.page)
                onCurrentIndexChanged: scroll.contentY = 0

                Page {
                    SettingLine {
                        label: qsTr("Language")
                        UiSelect { objectName: "language"; implicitWidth: 230; text: qsTr("Language"); model: Languages.options; currentKey: Languages.selected; onActivated: key => Languages.select(key) }
                    }
                    SettingLine {
                        label: qsTr("Theme")
                        UiSelect {
                            implicitWidth: 230
                            text: qsTr("Theme")
                            currentKey: UiSettings.style
                            model: [{ key: "default", label: qsTr("Dark") }, { key: "light", label: qsTr("Light") }, { key: "system", label: qsTr("As in Windows") }]
                            onActivated: key => UiSettings.style = key
                        }
                    }
                    SettingLine {
                        label: qsTr("Motion")
                        hint: qsTr("Waves, flights and smooth transitions. If effects are off in Windows, they are off here too.")
                        UiSwitch { checked: !Theme.calm; Accessible.name: qsTr("Motion"); onToggled: { Theme.calm = !checked; UiSettings.setLayoutValue("calm", !checked) } }
                    }
                    SettingLine { label: qsTr("Folder tree above the files"); Toggle { option: "tree" } }
                    SettingLine { label: qsTr("Show hidden files on this computer"); Toggle { option: "localHidden" } }
                    SettingLine { label: qsTr("Show hidden files on servers"); hint: qsTr("For example .htaccess"); Toggle { option: "remoteHidden" } }
                    Item { Layout.fillHeight: true }
                }
                Page {
                    SettingLine {
                        label: qsTr("When uploading, files with the same name")
                        hint: qsTr("Folders are always merged; files that are only at the destination are never touched.")
                        Choice { objectName: "onUpload"; option: "onUpload"; model: Format.actions }
                    }
                    SettingLine { label: qsTr("When downloading, files with the same name"); Choice { option: "onDownload"; model: Format.actions } }
                    SettingLine { label: qsTr("Files at once, over all servers"); NumberField { option: "transfers"; from: 1; to: 32 } }
                    SettingLine {
                        label: qsTr("Of those, uploads and downloads")
                        hint: qsTr("0: no limit of its own")
                        NumberField { option: "uploads"; to: 32; implicitWidth: 64 }
                        NumberField { option: "downloads"; to: 32; implicitWidth: 64 }
                    }
                    SettingLine { label: qsTr("Upload limit, KB/s"); hint: qsTr("0: no limit"); NumberField { option: "upLimit"; to: 10000000 } }
                    SettingLine { label: qsTr("Download limit, KB/s"); hint: qsTr("0: no limit"); NumberField { option: "downLimit"; to: 10000000 } }
                    SettingLine {
                        label: qsTr("Replace files under a temporary name")
                        hint: qsTr("The old file on the server stays in place until the new one has arrived whole.")
                        Toggle { option: "safeUpload" }
                    }
                    SettingLine { label: qsTr("Keep the dates of files"); Toggle { option: "keepTimes" } }
                    Item { Layout.fillHeight: true }
                }
                Page {
                    SettingLine {
                        label: qsTr("Double click on a file")
                        Choice { option: "doubleClick"; model: [{ key: "transfer", label: qsTr("Transfers it") }, { key: "queue", label: qsTr("Adds it to the queue") }, { key: "edit", label: qsTr("Opens it for editing") }] }
                    }
                    SettingLine {
                        label: qsTr("Editor")
                        hint: qsTr("Empty: the program Windows opens such files with")
                        UiInput { id: editor; implicitWidth: 180; text: root.v.editor; field.onEditingFinished: Options.set("editor", text.trim()); onTextChanged: if (text === "") Options.set("editor", "") }
                        UiButton { size: "icon"; variant: "outline"; iconPath: Icons.folderOpen; Accessible.name: qsTr("Browse…"); onClicked: { const f = Desktop.pickFile(root.parent.Window.window, qsTr("Choose an editor"), qsTr("Programs") + "|*.exe", root.v.editor); if (f !== "") Options.set("editor", f) } }
                    }
                    SettingLine {
                        label: qsTr("After a file from a server is saved")
                        Choice { option: "editUpload"; model: [{ key: "ask", label: qsTr("Ask whether to upload it") }, { key: "always", label: qsTr("Upload it at once") }] }
                    }
                    Item { Layout.fillHeight: true }
                }
                Page {
                    Label { Layout.fillWidth: true; text: qsTr("Files and folders with these names are neither shown nor transferred, on both sides."); color: Theme.textDim; wrapMode: Text.Wrap }
                    Repeater {
                        model: Options.filterSets
                        SettingLine {
                            id: setLine
                            required property var modelData
                            label: ({ vcs: qsTr("Version control"), node: qsTr("Node.js packages"), system: qsTr("System files"), temp: qsTr("Temporary files") })[modelData.key]
                            hint: modelData.masks.join("  ")
                            UiSwitch { objectName: "filter_" + setLine.modelData.key; checked: Options.activeSets.includes(setLine.modelData.key); Accessible.name: setLine.label; onToggled: Options.toggleSet(setLine.modelData.key, checked) }
                        }
                    }
                    Field {
                        label: qsTr("Your own masks")
                        UiArea {
                            id: masks
                            objectName: "ownMasks"
                            function commit() { Options.set("masks", text) }
                            Layout.fillWidth: true
                            text: root.v.masks
                            placeholderText: "*.log"
                            area.onActiveFocusChanged: if (!area.activeFocus) commit()
                        }
                        Label { Layout.fillWidth: true; text: qsTr("One per line. * is any text, ? any character; a slash at the end is for folders only: cache/"); color: Theme.textDim; font.pixelSize: Theme.textXs; wrapMode: Text.Wrap }
                    }
                    Item { Layout.fillHeight: true }
                }
                Page {
                    SettingLine { label: qsTr("Wait for an answer, seconds"); NumberField { option: "timeout"; from: 5; to: 600 } }
                    SettingLine {
                        label: qsTr("Tries after a failure, and seconds between them")
                        NumberField { option: "retries"; to: 99; implicitWidth: 64 }
                        NumberField { option: "retryDelay"; to: 600; implicitWidth: 64 }
                    }
                    SettingLine {
                        label: qsTr("Active mode")
                        hint: qsTr("The server connects back to this computer. Needed for a few old servers only.")
                        Toggle { option: "activeMode" }
                    }
                    SettingLine { visible: root.v.activeMode; label: qsTr("Address to announce"); hint: qsTr("Empty: the one of this computer"); TextLine { option: "activeAddress" } }
                    SettingLine {
                        visible: root.v.activeMode
                        label: qsTr("Ports from and to")
                        hint: qsTr("0: any")
                        NumberField { option: "activeFrom"; to: 65535 }
                        NumberField { option: "activeTo"; to: 65535 }
                    }
                    SettingLine {
                        label: qsTr("Proxy server")
                        Choice { option: "proxyKind"; model: [{ key: "", label: qsTr("None") }, { key: "socks5", label: "SOCKS5" }, { key: "http", label: "HTTP CONNECT" }] }
                    }
                    RowLayout {
                        visible: root.v.proxyKind !== ""
                        Layout.fillWidth: true
                        spacing: Theme.sp(3)
                        Field { label: qsTr("Address"); TextLine { option: "proxyHost"; Layout.fillWidth: true } }
                        Field { label: qsTr("Port"); Layout.fillWidth: false; NumberField { option: "proxyPort"; from: 1; to: 65535 } }
                    }
                    RowLayout {
                        visible: root.v.proxyKind !== ""
                        Layout.fillWidth: true
                        spacing: Theme.sp(3)
                        Field { label: qsTr("User name"); TextLine { option: "proxyUser"; Layout.fillWidth: true } }
                        Field {
                            label: qsTr("Password")
                            UiInput { id: proxyPassword; Layout.fillWidth: true; field.echoMode: TextInput.Password; placeholderText: qsTr("unchanged"); field.onEditingFinished: if (text !== "") Core.call("proxy_password", { password: text }, () => Options.apply()) }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
                AboutPage {
                    Layout.fillWidth: true
                    shown: root.opened && root.page === "about"
                    onRestartRequested: { root.close(); root.restartRequested() }
                }
            }
        }
    }

    footerLeftItems: Label { visible: root.page !== "about"; text: "Flux FTP " + Qt.application.version; color: Theme.textFaint; font.pixelSize: Theme.textXs }
    footerItems: UiButton { objectName: "settingsDone"; text: qsTr("Done"); onClicked: root.close() }
}
