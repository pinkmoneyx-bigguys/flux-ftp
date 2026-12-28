pragma Singleton
import QtQuick

// SVG path data of the icon set, all on the 24x24 grid, stroked (draw them with controls/Icon.qml).
// Window and form glyphs come from Flux; the rest follows Lucide's shapes as paths.
QtObject {
    // --- Window and form controls (Flux) ---------------------------------------------------------
    readonly property string minimize: "M2.4 12h19.2"
    readonly property string maximize: "M8.4 2.4h7.2a6 6 0 0 1 6 6v7.2a6 6 0 0 1-6 6H8.4a6 6 0 0 1-6-6V8.4a6 6 0 0 1 6-6z"
    readonly property string close: "M3.6 3.6l16.8 16.8M20.4 3.6L3.6 20.4"
    readonly property string check: "M5 12.5l4.5 4.5L19 7.5"
    readonly property string chevronDown: "M6 9l6 6 6-6"
    readonly property string chevronRight: "M9 18l6-6-6-6"
    readonly property string chevronUp: "M18 15l-6-6-6 6"
    readonly property string x: "M18 6 6 18M6 6l12 12"
    readonly property string minus: "M5 12h14"
    readonly property string plus: "M12 5v14M5 12h14"
    readonly property string loader: "M21 12a9 9 0 1 1-6.2-8.6"
    readonly property string info: "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 16v-4.5M12 8h.01"
    readonly property string clock: "M12 7v5l3 2M21 12a9 9 0 1 1-9-9"
    readonly property string settings: "M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1M15 4v4M9 10v4M17 16v4"
    readonly property string search: "M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4"
    readonly property string trash: "M4 7h16M10 11v6M14 11v6M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12M9 7V4h6v3"
    readonly property string more: "M5 12h.01M12 12h.01M19 12h.01"
    readonly property string pause: "M9 5v14M15 5v14"
    readonly property string play: "M7 4.5v15l12-7.5z"

    // --- Things ----------------------------------------------------------------------------------
    // Знак Flux FTP (он же на значке программы, tools/make_ico.py): волна Flux между двумя берегами
    readonly property string logo: "M5.5 12A1.25 1.25 0 1 1 3 12A1.25 1.25 0 1 1 5.5 12ZM21 12A1.25 1.25 0 1 1 18.5 12A1.25 1.25 0 1 1 21 12ZM5.5 12C7.6 12 7.4 7.5 9.1 7.5C11.2 7.5 12.8 16.5 14.9 16.5C16.6 16.5 16.4 12 18.5 12"
    readonly property string archive: "M3 3h18a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM4 8v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8M10 12h4"
    readonly property string lock: "M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2zM7 11V7a5 5 0 0 1 10 0v4"
    readonly property string key: "M15.5 7.5l2.3 2.3a1 1 0 0 0 1.4 0l2.1-2.1a1 1 0 0 0 0-1.4L19 4M21 2l-9.6 9.6M7.5 10a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11z"
    readonly property string pencil: "M21.17 6.81a1 1 0 0 0-3.99-3.99L3.84 16.17a2 2 0 0 0-.5.83l-1.32 4.35a.5.5 0 0 0 .62.62l4.35-1.32a2 2 0 0 0 .83-.5zM15 5l4 4"
    readonly property string gauge: "M12 14l4-4M3.34 19a10 10 0 1 1 17.32 0"

    // --- Places and files ------------------------------------------------------------------------
    readonly property string up: "M5 12l7-7 7 7M12 19V5"
    readonly property string back: "M19 12H5M12 19l-7-7 7-7"
    readonly property string forward: "M5 12h14M12 5l7 7-7 7"
    readonly property string folder: "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"
    readonly property string folderOpen: "M6 14l1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"
    readonly property string swap: "M8 3L4 7l4 4M4 7h16M16 21l4-4-4-4M20 17H4"
    readonly property string file: "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5"
    readonly property string image: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM9 7a2 2 0 1 0 0 4 2 2 0 0 0 0-4zM21 15l-3.09-3.09a2 2 0 0 0-2.82 0L6 21"
    readonly property string film: "M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM8 4v16M16 4v16M4 9h4M4 15h4M16 9h4M16 15h4"
    readonly property string code: "M16 18l6-6-6-6M8 6l-6 6 6 6"
    readonly property string drive: "M22 12H2M5.45 5.11L2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11zM6 16h.01M10 16h.01"
    readonly property string star: "M12 3l2.6 5.6 6.1.7-4.5 4.2 1.2 6L12 16.6 6.6 19.5l1.2-6L3.3 9.3l6.1-.7z"
    readonly property string home: "M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8M3 10a2 2 0 0 1 .71-1.53l7-6a2 2 0 0 1 2.58 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"
    readonly property string list: "M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"
    readonly property string copy: "M8 8h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H10a2 2 0 0 1-2-2zM4 16a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2"

    // --- Flux FTP (Lucide) ---
    readonly property string view: "M2.06 12.35a1 1 0 0 1 0-.7 10.75 10.75 0 0 1 19.88 0 1 1 0 0 1 0 .7 10.75 10.75 0 0 1-19.88 0M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"
    readonly property string server: "M4 2h16a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2zM4 14h16a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2zM6 6h.01M6 18h.01"
    readonly property string monitor: "M4 3h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM8 21h8M12 17v4"
    readonly property string download: "M12 4v12M7 11l5 5 5-5M5 20h14"
    readonly property string upload: "M12 16V4M7 9l5-5 5 5M5 20h14"
    readonly property string refresh: "M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8M21 3v5h-5M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16M8 16H3v5"
    readonly property string folderPlus: "M12 10v6M9 13h6M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2z"
    readonly property string plug: "M12 22v-5M9 8V2M15 8V2M18 8v5a4 4 0 0 1-4 4h-4a4 4 0 0 1-4-4V8z"
    readonly property string unplug: "M19 5l3-3M2 22l3-3M6.3 20.3a2.4 2.4 0 0 0 3.4 0L12 18l-6-6-2.3 2.3a2.4 2.4 0 0 0 0 3.4zM7.5 13.5L10 11M10.5 16.5L13 14M12 6l6 6 2.3-2.3a2.4 2.4 0 0 0 0-3.4l-2.6-2.6a2.4 2.4 0 0 0-3.4 0z"
    readonly property string lockOpen: "M5 11h14a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2zM7 11V7a5 5 0 0 1 9.9-1"
    readonly property string terminal: "M4 17l6-6-6-6M12 19h8"
    readonly property string alert: "M21.7 18l-8-14a2 2 0 0 0-3.5 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.7-3zM12 9v4M12 17h.01"
    readonly property string open: "M15 3h6v6M10 14L21 3M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"
    readonly property string link: "M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"
    readonly property string music: "M9 18V5l12-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM21 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z"
    readonly property string docText: "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5M9 13h6M9 17h6"
    readonly property string app: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM3 9h18"
}
