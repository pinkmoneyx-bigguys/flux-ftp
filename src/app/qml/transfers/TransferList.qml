import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import FluxFtp

// Партии передач строками, как таблица Flux Torrent
Item {
    id: root

    signal errorsRequested(var batch)

    ListView {
        id: list
        objectName: "transferList"
        anchors.fill: parent
        model: Transfers
        clip: true
        interactive: false
        SmoothWheel { step: 108 }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 10 }
        add: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.durMed }
            NumberAnimation { property: "x"; from: -16; to: 0; duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
        }
        remove: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "opacity"; to: 0; duration: Theme.durFast }
            NumberAnimation { property: "x"; to: 24; duration: Theme.durFast }
        }
        displaced: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation { property: "y"; duration: Theme.durSlow; easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve }
            NumberAnimation { property: "opacity"; to: 1; duration: Theme.durFast }
            NumberAnimation { property: "x"; to: 0; duration: Theme.durFast }
        }

        delegate: Rectangle {
            id: row
            required property var batch
            required property int index
            readonly property bool up: batch.direction === "upload"
            readonly property bool active: !batch.settled
            readonly property color tint: batch.state === "failed" ? Theme.error : batch.state === "cancelled" ? Theme.warn : up ? Theme.upload : Theme.download
            readonly property real part: batch.state === "done" ? 1
                                       : batch.state === "failed" ? batch.filesDone / Math.max(1, batch.filesDone + batch.errorCount)
                                       : batch.bytesTotal > 0 ? batch.bytesDone / batch.bytesTotal
                                       : batch.filesTotal > 0 ? batch.filesDone / batch.filesTotal : 0
            readonly property string stateText: {
                switch (batch.state) {
                case "scanning": return "Считаем файлы: " + batch.filesTotal
                case "running": return batch.filesTotal > 1 ? batch.filesDone + " из " + Format.files(batch.filesTotal) + (batch.current ? "  " + batch.current : "")
                                                           : up ? "Отправляем на сервер" : "Скачиваем"
                case "done": return (up ? "Отправлено" : "Скачано") + (batch.filesTotal > 1 ? ": " + Format.files(batch.filesTotal) : "")
                case "cancelled": return "Остановлено"
                default: return batch.errorCount === 1 && batch.errors.length > 0 ? batch.errors[0].message : "Не передано: " + Format.files(batch.errorCount)
                }
            }

            readonly property bool narrow: width < 860
            readonly property bool tiny: width < 740
            width: ListView.view.width
            height: 54
            color: hover.hovered ? Theme.alpha(Theme.muted, 0.5) : Theme.alpha(Theme.muted, 0)
            Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durFast } }
            HoverHandler { id: hover }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.sp(4)
                anchors.rightMargin: Theme.sp(3)
                spacing: 12

                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 9
                    color: Theme.alpha(row.tint, 0.14)
                    border.width: 1
                    border.color: Theme.alpha(row.tint, 0.24)
                    Behavior on color { enabled: !Theme.reducedMotion; ColorAnimation { duration: Theme.durMed } }
                    // стрелка сменяется галочкой, когда всё доехало
                    Repeater {
                        model: [
                            { on: row.active, icon: row.up ? Icons.forward : Icons.back },
                            { on: row.batch.state === "done", icon: Icons.check },
                            { on: row.batch.state === "failed", icon: Icons.alert },
                            { on: row.batch.state === "cancelled", icon: Icons.pause }]
                        Icon {
                            required property var modelData
                            anchors.centerIn: parent
                            path: modelData.icon
                            size: 16
                            strokeWidth: 1.9
                            color: row.tint
                            opacity: modelData.on ? 1 : 0
                            scale: modelData.on ? 1 : 0.6
                            Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durFast } }
                            Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.durSlow; easing.type: Easing.OutBack } }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 120
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: row.batch.title
                        color: Theme.text
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textSm
                        font.weight: Font.Medium
                        elide: Text.ElideMiddle
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.stateText
                        color: row.batch.state === "running" ? Theme.textDim : row.tint
                        font.family: Theme.fontText
                        font.pixelSize: Theme.textXs
                        elide: Text.ElideRight
                    }
                }
                Text {
                    visible: !row.narrow
                    Layout.preferredWidth: 128
                    text: row.active && row.batch.bytesDone > 0 ? Format.size(row.batch.bytesDone) + " из " + Format.size(row.batch.bytesTotal) : Format.size(row.batch.bytesTotal)
                    color: Theme.textDim
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                UiProgress {
                    Layout.preferredWidth: row.tiny ? 90 : 150
                    Layout.leftMargin: 6
                    value: row.part
                    color: row.tint
                    active: row.active
                }
                Text {
                    Layout.preferredWidth: 36
                    text: Math.floor(row.part * 100) + "%"
                    color: Theme.textDim
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                RollingText {
                    Layout.preferredWidth: 84
                    identity: row.batch.id
                    value: row.batch.speed
                    text: row.active ? Format.speed(row.batch.speed) : "—"
                    color: row.active && row.batch.speed > 0 ? row.tint : Theme.textFaint
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                Text {
                    Layout.preferredWidth: 62
                    text: row.active ? Format.eta(row.batch.eta) : "—"
                    color: row.active ? Theme.text : Theme.textFaint
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                }
                RowLayout {
                    Layout.fillWidth: false
                    Layout.preferredWidth: 88
                    spacing: 2
                    Item { Layout.fillWidth: true }
                    ToolIcon { visible: row.batch.errorCount > 0; placement: "top"; text: "Что не передалось"; iconPath: Icons.list; onClicked: root.errorsRequested(row.batch) }
                    ToolIcon { objectName: "retryBatch"; visible: row.batch.settled && row.batch.canRetry; placement: "top"; text: "Повторить"; iconPath: Icons.refresh; onClicked: Core.call("batch_retry", { id: row.batch.id }) }
                    ToolIcon {
                        objectName: "stopBatch"
                        placement: "top"
                        text: row.active ? "Остановить" : "Убрать из списка"
                        iconPath: Icons.x
                        onClicked: Core.call(row.active ? "batch_cancel" : "batch_dismiss", { id: row.batch.id })
                    }
                }
            }
        }
    }
    Text {
        anchors.centerIn: parent
        visible: list.count === 0
        text: "Перетащите файлы с одной стороны на другую"
        color: Theme.textFaint
        font.family: Theme.fontText
        font.pixelSize: Theme.textSm
    }
}
