import QtQuick
import QtQuick.Layouts
import FluxFtp

UiDialog {
    id: root

    title: "Настройки"
    preferredWidth: 480

    component Line: RowLayout {
        id: line
        property string label
        property string hint
        default property alias control: holder.data
        Layout.fillWidth: true
        spacing: Theme.sp(4)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text { Layout.fillWidth: true; text: line.label; color: Theme.text; font.family: Theme.fontText; font.pixelSize: Theme.textSm; font.weight: Font.Medium }
            Text { visible: line.hint !== ""; Layout.fillWidth: true; text: line.hint; color: Theme.textDim; font.family: Theme.fontText; font.pixelSize: Theme.textXs; wrapMode: Text.Wrap }
        }
        RowLayout { id: holder }
    }

    Line {
        label: "Тема"
        UiSelect {
            implicitWidth: 170
            text: "Тема"
            currentKey: UiSettings.style
            model: [{ key: "default", label: "Тёмная" }, { key: "light", label: "Светлая" }, { key: "system", label: "Как в Windows" }]
            onActivated: key => UiSettings.style = key
        }
    }
    Line {
        label: "Анимация"
        hint: "Волны, перелёты и плавные переходы. Если эффекты выключены в самой Windows, их не будет и здесь."
        UiSwitch { checked: !Theme.calm; Accessible.name: "Анимация"; onToggled: { Theme.calm = !checked; UiSettings.setLayoutValue("calm", !checked) } }
    }
    Line {
        label: "Скрытые файлы на компьютере"
        UiSwitch { checked: Session.local.showHidden; Accessible.name: "Скрытые файлы на компьютере"; onToggled: { Session.local.showHidden = checked; UiSettings.setLayoutValue("localHidden", checked) } }
    }
    Line {
        label: "Скрытые файлы на сервере"
        hint: "Например, .htaccess"
        UiSwitch { checked: Session.remote.showHidden; Accessible.name: "Скрытые файлы на сервере"; onToggled: { Session.remote.showHidden = checked; UiSettings.setLayoutValue("remoteHidden", checked) } }
    }

    footerLeftItems: Text { text: "Flux FTP " + Qt.application.version; color: Theme.textFaint; font.family: Theme.fontText; font.pixelSize: Theme.textXs }
    footerItems: UiButton { text: "Готово"; onClicked: root.close() }
}
