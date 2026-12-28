import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Правая половина, пока сервера нет: форма подключения, а во время подключения — канал, который
// проводит линию к серверу по мере того, как проходят этапы.
Item {
    id: root

    readonly property bool connecting: Session.status === "connecting"
    // сервер из списка, для которого не хватает пароля
    readonly property var asked: Session.form ? Session.form.site : null

    function focusForm() { asked ? password.field.forceActiveFocus() : address.field.forceActiveFocus() }
    function fill(url) {
        address.text = url
        address.field.forceActiveFocus()
    }
    function submit() {
        if (asked) {
            const site = Object.assign({}, asked, { remembered: remember.checked })
            const secret = password.text
            Session.saveSite(site, secret, saved => Session.connectTo(saved, secret))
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
        const port = parsed.port ?? (security.currentKey === "implicit" ? 990 : 21)
        // тот же сервер во второй раз в список не добавляем
        const same = Session.sites.find(s => s.host === parsed.host && s.port === port && s.user === name)
        const site = Object.assign(Session.blank(), same ?? {}, {
            host: parsed.host, port, user: name, remembered: remember.checked,
            security: parsed.security && parsed.security !== "auto" ? parsed.security : security.currentKey
        })
        if (parsed.path)
            site.path = parsed.path
        Session.saveSite(site, secret !== "" ? secret : null, saved => {
            Session.connectTo(saved, secret !== "" || name === "" ? secret : null)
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

    // --- Форма -----------------------------------------------------------------------------------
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
        Text {
            Layout.fillWidth: true
            text: root.asked ? "Пароль для «" + Session.label(root.asked) + "»" : "Подключитесь к серверу"
            color: Theme.text
            font.family: Theme.fontText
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
            Text {
                id: errorText
                x: 34
                y: 9
                width: parent.width - 44
                text: parent.message
                color: Theme.text
                font.family: Theme.fontText
                font.pixelSize: Theme.textSm
                wrapMode: Text.Wrap
            }
        }
        UiButton {
            visible: Session.error !== "" && Session.site !== null && !root.asked
            Layout.fillWidth: true
            text: "Попробовать «" + Session.siteName + "» ещё раз"
            iconPath: Icons.refresh
            onClicked: Session.connectTo(Session.site, null)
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
                placeholderText: "Адрес или ссылка ftp://"
                onAccepted: user.field.forceActiveFocus()
            }
            UiInput {
                id: user
                objectName: "connectUser"
                visible: !root.asked
                Layout.fillWidth: true
                iconPath: Icons.pencil
                placeholderText: "Имя пользователя (пусто — анонимно)"
                onAccepted: password.field.forceActiveFocus()
            }
            UiInput {
                id: password
                objectName: "connectPassword"
                Layout.fillWidth: true
                iconPath: Icons.key
                placeholderText: "Пароль"
                field.echoMode: TextInput.Password
                onAccepted: root.submit()
            }
            UiSelect {
                id: security
                visible: !root.asked
                Layout.fillWidth: true
                iconPath: Icons.lock
                text: "Шифрование"
                currentKey: "auto"
                model: Format.securityModes
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            UiCheckBox { id: remember; checked: true; Accessible.name: "Запомнить пароль" }
            Text {
                Layout.fillWidth: true
                text: "Запомнить пароль в Windows"
                color: Theme.textDim
                font.family: Theme.fontText
                font.pixelSize: Theme.textSm
                TapHandler { onTapped: remember.toggle() }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.sp(2)
            UiButton { visible: root.asked !== null; variant: "outline"; text: "Другой сервер"; onClicked: { Session.form = null; Session.error = "" } }
            UiButton {
                objectName: "connectButton"
                Layout.fillWidth: true
                variant: Session.error !== "" && !root.asked ? "outline" : "default"
                text: "Подключиться"
                enabled: root.asked !== null || address.text.trim() !== ""
                onClicked: root.submit()
            }
        }
    }

    // --- Подключение -----------------------------------------------------------------------------
    Item {
        id: progress
        anchors.centerIn: parent
        width: Math.min(360, root.width - 48)
        height: 170
        opacity: root.connecting ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durMed } }

        readonly property var stages: ({ tcp: 0.3, tls: 0.56, auth: 0.8, ready: 1 })
        readonly property var words: ({ tcp: "Ищем сервер", tls: "Включаем шифрование", auth: "Входим", ready: "Готово" })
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
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: progress.words[Session.phase] ?? ""
                color: Theme.text
                font.family: Theme.fontText
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Session.site ? Session.site.host : ""
                color: Theme.textDim
                font.family: Theme.fontText
                font.pixelSize: Theme.textSm
            }
        }
        UiButton {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            variant: "outline"
            text: "Отмена"
            opacity: Session.phase === "ready" ? 0 : 1
            onClicked: Session.disconnect()
        }
    }
}
