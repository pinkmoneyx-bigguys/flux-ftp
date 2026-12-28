.pragma library

// The setup's words in Flux FTP's languages. t(lang, key, ...args): %1, %2… are replaced by args; a
// key a language lacks falls back to English.

var languages = [
    { code: "en", name: "English" },
    { code: "ru", name: "Русский" }
]

var strings = {
    en: {
        "window.title": "Flux FTP setup",
        "step.welcome": "Welcome",
        "step.options": "Options",
        "step.install": "Installing",
        "step.done": "Done",
        "step.confirm": "Confirm",
        "step.remove": "Removing",
        "welcome.title": "Install Flux FTP",
        "welcome.text": "An FTP client in Flux’s look: your computer on the left, the server on the right, and you can see every file cross over.",
        "welcome.reinstall": "Flux FTP %1 is installed. This setup puts version %2 in its place; your servers, settings and saved passwords stay.",
        "feature.sides": "Both sides in view",
        "feature.sides.text": "Drag files and folders across, both ways at once.",
        "feature.secure": "Encrypted when it can be",
        "feature.secure.text": "FTPS, and passwords kept by Windows.",
        "feature.flow": "See it move",
        "feature.flow.text": "The wave shows progress and speed.",
        "options.title": "Where to install",
        "options.text": "Flux FTP installs for you alone — no administrator rights needed.",
        "options.folder": "Folder",
        "options.browse": "Browse…",
        "options.space": "Needs %1 · %2 free",
        "options.desktop": "Shortcut on the desktop",
        "options.links": "Offer Flux FTP for ftp:// links",
        "problem.notEmpty": "This folder has other files in it. Pick an empty folder or a new one.",
        "problem.notWritable": "You can’t write to this folder. Pick another one, for example in your user folder.",
        "problem.noSpace": "There is not enough free space on this drive.",
        "problem.relative": "Enter a full path, like C:\\Users\\…",
        "install.title": "Installing Flux FTP",
        "remove.working": "Removing Flux FTP",
        "install.copying": "Copying %1",
        "install.finishing": "Finishing…",
        "running.title": "Flux FTP is running",
        "running.text": "Close Flux FTP so its files can be replaced.",
        "running.close": "Close Flux FTP",
        "failed.title": "Something went wrong",
        "failed.text": "This file could not be written:",
        "done.title": "Flux FTP is ready",
        "done.text": "Find it in the Start menu.",
        "done.launch": "Open Flux FTP now",
        "uninstall.title": "Remove Flux FTP?",
        "uninstall.text": "Flux FTP %1 will be removed from this computer. Your files stay where they are, on this computer and on the servers.",
        "uninstall.data": "Also delete my servers, settings and saved passwords",
        "removed.title": "Flux FTP was removed",
        "removed.text": "Thanks for trying it.",
        "button.next": "Next",
        "button.back": "Back",
        "button.install": "Install",
        "button.cancel": "Cancel",
        "button.remove": "Remove",
        "button.finish": "Finish",
        "button.close": "Close",
        "button.retry": "Try again",
        "language": "Language",
        "units": "B KB MB GB TB"
    },
    ru: {
        "window.title": "Установка Flux FTP",
        "step.welcome": "Начало",
        "step.options": "Параметры",
        "step.install": "Установка",
        "step.done": "Готово",
        "step.confirm": "Подтверждение",
        "step.remove": "Удаление",
        "welcome.title": "Установить Flux FTP",
        "welcome.text": "FTP-клиент в стиле Flux: слева компьютер, справа сервер, и видно, как каждый файл перебирается с одной стороны на другую.",
        "welcome.reinstall": "Flux FTP %1 уже установлен. Установщик заменит его версией %2, а ваши серверы, настройки и сохранённые пароли останутся.",
        "feature.sides": "Обе стороны перед глазами",
        "feature.sides.text": "Файлы и папки перетаскиваются в обе стороны сразу.",
        "feature.secure": "Шифрование, если сервер умеет",
        "feature.secure.text": "FTPS, а пароли хранит Windows.",
        "feature.flow": "Видно, как идёт передача",
        "feature.flow.text": "Волна показывает прогресс и скорость.",
        "options.title": "Куда установить",
        "options.text": "Flux FTP устанавливается только для вас — права администратора не нужны.",
        "options.folder": "Папка",
        "options.browse": "Обзор…",
        "options.space": "Нужно %1 · свободно %2",
        "options.desktop": "Ярлык на рабочем столе",
        "options.links": "Предлагать Flux FTP для ссылок ftp://",
        "problem.notEmpty": "В этой папке уже есть другие файлы. Выберите пустую или новую папку.",
        "problem.notWritable": "Нет прав на запись в эту папку. Выберите другую, например в своей папке пользователя.",
        "problem.noSpace": "На этом диске не хватает свободного места.",
        "problem.relative": "Введите полный путь, например C:\\Users\\…",
        "install.title": "Устанавливаем Flux FTP",
        "remove.working": "Удаляем Flux FTP",
        "install.copying": "Копируем %1",
        "install.finishing": "Завершаем…",
        "running.title": "Flux FTP запущен",
        "running.text": "Закройте Flux FTP, чтобы его файлы можно было заменить.",
        "running.close": "Закрыть Flux FTP",
        "failed.title": "Что-то пошло не так",
        "failed.text": "Не удалось записать файл:",
        "done.title": "Flux FTP готов",
        "done.text": "Он в меню «Пуск».",
        "done.launch": "Открыть Flux FTP",
        "uninstall.title": "Удалить Flux FTP?",
        "uninstall.text": "Flux FTP %1 будет удалён с этого компьютера. Ваши файлы останутся на месте — и на компьютере, и на серверах.",
        "uninstall.data": "Удалить также мои серверы, настройки и сохранённые пароли",
        "removed.title": "Flux FTP удалён",
        "removed.text": "Спасибо, что попробовали.",
        "button.next": "Далее",
        "button.back": "Назад",
        "button.install": "Установить",
        "button.cancel": "Отмена",
        "button.remove": "Удалить",
        "button.finish": "Готово",
        "button.close": "Закрыть",
        "button.retry": "Повторить",
        "language": "Язык",
        "units": "Б КБ МБ ГБ ТБ"
    }
}

function t(lang, key) {
    var table = strings[lang] || strings.en
    var text = table[key]
    if (text === undefined)
        text = strings.en[key]
    if (text === undefined)
        return key
    for (var i = 2; i < arguments.length; ++i)
        text = text.replace("%" + (i - 1), arguments[i])
    return text
}
