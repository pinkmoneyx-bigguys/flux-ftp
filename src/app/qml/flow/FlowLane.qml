import QtQuick
import FluxFtp

// Одна дорожка канала: где сейчас голова волны, какой у неё размах и видна ли она вообще.
// Числа ведёт tick() каждый кадр, поэтому скорость и прогресс перетекают, а не прыгают.
QtObject {
    id: lane

    property int direction: 1 // 1 — отправка, -1 — скачивание
    // {active, scanning, progress, speed} из Transfers
    property var info: ({ active: 0 })
    property color tint

    property real head: 0
    property real amp: 0
    property real shown: 0
    property real flow: 0
    // партии, которые дойдут до берега вместе с волной
    property var arriving: []
    readonly property bool busy: info.active > 0
    readonly property bool awake: busy || shown > 0.002 || arriving.length > 0

    signal arrived(var batches)

    // Партия закончилась. Последняя в своём направлении доезжает до конца, остальные показываем сразу.
    function finish(batch) {
        if (busy) {
            arrived([batch])
            return
        }
        arriving = arriving.concat([batch])
    }
    function reset() {
        arriving = []
        head = amp = shown = 0
    }

    function tick(dt) {
        dt = Math.min(dt, 0.05)
        const landing = arriving.length > 0
        const ease = r => 1 - Math.exp(-dt * r)
        if (busy) {
            head += (info.progress - head) * ease(6)
        } else if (landing) {
            head += (1 - head) * ease(6) + dt * 0.35
            if (head >= 0.995) {
                head = 1
                const list = arriving
                arriving = []
                arrived(list)
            }
        }
        // размах растёт с логарифмом скорости: и мегабайт, и сто мегабайт в секунду видны
        const push = busy ? 3 + Math.min(6.5, Math.log2(1 + (info.speed ?? 0) / 131072)) : landing ? 4 : 0
        amp += (push - amp) * ease(landing || busy ? 5 : 9)
        shown += ((busy || landing ? 1 : 0) - shown) * ease(busy || landing ? 12 : 5)
        flow += dt * (4.5 + amp * 0.55)
        if (!awake || (!busy && !landing && shown < 0.01)) {
            shown = 0
            head = 0
            amp = 0
        }
    }
}
