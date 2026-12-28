import QtQuick
import FluxFtp

// The line of the channel (a shader): the part drawn so far and the waves of both lanes
ShaderEffect {
    property real drawn: 1
    property FlowLane upLane
    property FlowLane downLane
    property real spread: 0 // how far the lanes part from the middle

    property real dpr: Screen.devicePixelRatio
    property real pad: 0
    property vector2d size: Qt.vector2d(width, height)
    property color baseColor: Theme.alpha(Theme.text, 0.26)
    property color upColor: Theme.upload
    property color downColor: Theme.download
    property vector4d up: upLane ? Qt.vector4d(upLane.head, upLane.amp, upLane.shown, upLane.flow) : Qt.vector4d(0, 0, 0, 0)
    property vector4d down: downLane ? Qt.vector4d(downLane.head, downLane.amp, downLane.shown, downLane.flow) : Qt.vector4d(0, 0, 0, 0)
    property vector2d offsets: Qt.vector2d(-spread, spread)

    fragmentShader: "qrc:/flux/shaders/channel.frag.qsb"
}
