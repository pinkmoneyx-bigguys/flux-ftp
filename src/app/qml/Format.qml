pragma Singleton
import QtQuick

// Числа, даты и склонения для всего интерфейса
QtObject {
    readonly property var _units: ["Б", "КБ", "МБ", "ГБ", "ТБ"]

    function size(bytes) {
        if (bytes === undefined || bytes === null || bytes < 0)
            return "—"
        let i = 0
        while (bytes >= 1000 && i < _units.length - 1) {
            bytes /= 1024
            ++i
        }
        return bytes.toFixed(i > 0 && bytes < 10 ? 1 : 0).replace(".", ",") + " " + _units[i]
    }
    function speed(v) {
        return v > 0 ? size(v) + "/с" : "—"
    }
    function eta(sec) {
        if (sec === undefined || sec === null)
            return "—"
        if (sec < 60)
            return Math.max(1, Math.round(sec)) + " с"
        const m = Math.round(sec / 60)
        return m < 60 ? m + " мин" : Math.floor(m / 60) + " ч " + (m % 60) + " мин"
    }
    readonly property var _months: ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    function date(ms) {
        if (ms < 0)
            return "—"
        const d = new Date(ms), now = new Date()
        const time = String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0")
        if (d.toDateString() === now.toDateString())
            return "сегодня, " + time
        const day = d.getDate() + " " + _months[d.getMonth()]
        return d.getFullYear() === now.getFullYear() ? day + ", " + time : day + " " + d.getFullYear()
    }
    function plural(n, one, few, many) {
        const a = n % 10, b = n % 100
        return n + " " + (a === 1 && b !== 11 ? one : a >= 2 && a <= 4 && (b < 12 || b > 14) ? few : many)
    }
    function files(n) { return plural(n, "файл", "файла", "файлов") }
    function objects(n) { return plural(n, "объект", "объекта", "объектов") }

    readonly property var securityModes: [
        { key: "auto", label: "Шифровать, если сервер умеет" }, { key: "require", label: "Только с шифрованием (FTPS)" },
        { key: "implicit", label: "Неявный FTPS (порт 990)" }, { key: "plain", label: "Без шифрования" }
    ]

    // Вид файла: значок и оттенок плитки
    readonly property var _kinds: ({
        dir: [Icons.folder, "warn"], drive: [Icons.drive, "textDim"], link: [Icons.link, "cyan"],
        archive: [Icons.archive, "success"], image: [Icons.image, "violet"], video: [Icons.film, "pink"],
        audio: [Icons.music, "cyan"], code: [Icons.code, "info"], doc: [Icons.docText, "textDim"],
        exe: [Icons.app, "orange"], file: [Icons.file, "textDim"]
    })
    function kindIcon(category) { return (_kinds[category] ?? _kinds.file)[0] }
    function kindColor(category) { return Theme[(_kinds[category] ?? _kinds.file)[1]] }
}
