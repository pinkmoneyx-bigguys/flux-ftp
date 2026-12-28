import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Свойства сервера
UiDialog {
    id: root

    property var site: Session.blank()
    readonly property bool fresh: site.id === ""
    signal deleteRequested(var site)

    preferredWidth: 480
    title: fresh ? "Новый сервер" : "Сервер «" + Session.label(site) + "»"

    function edit(value) {
        site = value ?? Session.blank()
        name.text = site.name
        host.text = site.host
        port.text = site.port
        user.text = site.user
        password.text = ""
        security.currentKey = site.security
        path.text = site.path
        parallel.currentKey = String(site.parallel)
        remember.checked = site.remembered
        problem.text = ""
        open()
        host.field.forceActiveFocus()
    }
    function save(connect) {
        const parsed = Session.parseAddress(host.text)
        const number = parsed.port ?? parseInt(port.text)
        if (parsed.host === "") {
            problem.text = "Введите адрес сервера"
            return host.field.forceActiveFocus()
        }
        if (!(number > 0 && number < 65536)) {
            problem.text = "Порт — число от 1 до 65535"
            return port.field.forceActiveFocus()
        }
        const secret = password.text !== "" ? password.text : parsed.password ?? null
        const value = Object.assign({}, site, {
            name: name.text.trim(), host: parsed.host, port: number, user: user.text.trim() || parsed.user || "",
            security: parsed.security && parsed.security !== "auto" ? parsed.security : security.currentKey,
            path: path.text.trim() || parsed.path || "", parallel: parseInt(parallel.currentKey), remembered: remember.checked
        })
        Session.saveSite(value, secret, saved => {
            root.close()
            if (connect)
                Session.connectTo(saved, secret)
        })
    }

    component Field: ColumnLayout {
        property string label
        default property alias control: holder.data
        Layout.fillWidth: true
        Layout.preferredWidth: Layout.fillWidth ? 1 : -1
        spacing: 6
        Text { text: parent.label; color: Theme.text; font.family: Theme.fontText; font.pixelSize: Theme.textSm; font.weight: Font.Medium }
        ColumnLayout { id: holder; Layout.fillWidth: true }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(3)
        Field { label: "Адрес"; UiInput { id: host; objectName: "siteHost"; Layout.fillWidth: true; placeholderText: "ftp.example.ru"; onAccepted: root.save(true) } }
        Field { label: "Порт"; Layout.fillWidth: false; UiInput { id: port; Layout.preferredWidth: 84; clearable: false; field.validator: IntValidator { bottom: 1; top: 65535 } } }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(3)
        Field { label: "Имя пользователя"; UiInput { id: user; objectName: "siteUser"; Layout.fillWidth: true; placeholderText: "пусто — анонимно"; onAccepted: root.save(true) } }
        Field { label: "Пароль"; UiInput { id: password; objectName: "sitePassword"; Layout.fillWidth: true; field.echoMode: TextInput.Password; placeholderText: !root.fresh && root.site.remembered ? "сохранён" : ""; onAccepted: root.save(true) } }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(3)
        Field { label: "Шифрование"; UiSelect { id: security; Layout.fillWidth: true; text: "Шифрование"; model: Format.securityModes; onActivated: key => { if (key === "implicit" && port.text === "21") port.text = "990"; else if (key !== "implicit" && port.text === "990") port.text = "21" } } }
        Field { label: "Соединений"; Layout.fillWidth: false; UiSelect { id: parallel; implicitWidth: 84; text: "Соединений"; model: ["1", "2", "3", "4", "5", "6", "8"].map(n => ({ key: n, label: n })) } }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.sp(3)
        Field { label: "Название"; UiInput { id: name; Layout.fillWidth: true; placeholderText: "как показывать в списке" } }
        Field { label: "Открывать папку"; UiInput { id: path; Layout.fillWidth: true; placeholderText: "/" } }
    }
    RowLayout {
        spacing: 8
        UiCheckBox { id: remember; Accessible.name: "Запомнить пароль" }
        Text { text: "Запомнить пароль в Windows"; color: Theme.textDim; font.family: Theme.fontText; font.pixelSize: Theme.textSm; TapHandler { onTapped: remember.toggle() } }
    }
    Text { id: problem; visible: text !== ""; Layout.fillWidth: true; color: Theme.error; font.family: Theme.fontText; font.pixelSize: Theme.textSm }

    footerLeftItems: UiButton { visible: !root.fresh; variant: "ghost"; iconPath: Icons.trash; text: "Удалить"; onClicked: { root.close(); root.deleteRequested(root.site) } }
    footerItems: [
        UiButton { variant: "outline"; text: "Сохранить"; onClicked: root.save(false) },
        UiButton { objectName: "siteConnect"; text: "Подключиться"; onClicked: root.save(true) }
    ]
}
