import QtQuick
import FluxFtp

// One lane of the channel: where the head of the wave is, how far it swings and whether it shows at all.
// tick() moves the numbers every frame, so speed and progress flow instead of jumping.
QtObject {
    id: lane

    property int direction: 1 // 1: upload, -1: download
    // {active, scanning, progress, speed} from Transfers
    property var info: ({ active: 0 })
    property color tint

    property real head: 0
    property real amp: 0
    property real shown: 0
    property real flow: 0
    // batches that reach the shore together with the wave
    property var arriving: []
    readonly property bool busy: info.active > 0
    readonly property bool awake: busy || shown > 0.002 || arriving.length > 0

    signal arrived(var batches)

    // A batch has finished. The last one of its direction rides to the end, the others show at once.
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
        // the swing grows with the logarithm of the speed: one megabyte a second shows, and so do a hundred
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
