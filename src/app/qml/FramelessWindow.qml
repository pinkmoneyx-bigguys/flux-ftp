import QtQuick
import QtQuick.Controls.Basic
import QWindowKit
import FluxFtp

// A top-level window without the system frame: QWindowKit keeps native snap, shadow and rounded corners.
// The main window and every dialog window build on it. Set `titleArea` (the drag area), the caption
// buttons, and `hitTestItems` (clickable parts of the title area), then call present().
ApplicationWindow {
    id: window

    property bool quiet: false // the test bench: an invisible window without focus or mouse
    property Item titleArea: null
    property Item minimizeButton: null
    property Item maximizeButton: null
    property Item closeButton: null
    property list<Item> hitTestItems
    // show as soon as the component is complete (dialogs created on demand)
    property bool autoPresent: false
    readonly property alias agent: agent
    property bool _framed: false

    // shown by present() once the agent has made the window frameless (no frame flash)
    visible: false
    color: Theme.bg

    WindowAgent {
        id: agent
    }

    function setupFrame() {
        if (_framed)
            return
        agent.setup(window)
        // system surfaces (snap layout flyout, border) dark or light with the theme; Windows 11 22H2+
        if (SystemPrefs.windowsBuild >= 22621)
            agent.setWindowAttribute("dark-mode", !Theme.light)
        if (titleArea)
            agent.setTitleBar(titleArea)
        if (minimizeButton)
            agent.setSystemButton(WindowAgent.Minimize, minimizeButton)
        if (maximizeButton)
            agent.setSystemButton(WindowAgent.Maximize, maximizeButton)
        if (closeButton)
            agent.setSystemButton(WindowAgent.Close, closeButton)
        for (const item of hitTestItems)
            agent.setHitTestVisible(item, true)
        _framed = true
    }

    // Clickable items added to the title area after setup (menus built later)
    function registerHitTest(item) {
        if (_framed)
            agent.setHitTestVisible(item, true)
    }

    function present() {
        setupFrame()
        visible = true
        if (quiet)
            return
        raise()
        requestActivate()
    }

    Component.onCompleted: if (autoPresent) Qt.callLater(present)
}
