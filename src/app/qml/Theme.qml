pragma Singleton
import QtQuick
import FluxFtp

// Design tokens of the Flux shell. Everything visual reads its colors, radii, spacing, fonts and motion
// from here. The looks share the same token names:
//   "default" — the main look, after shadcn/ui (neutral dark palette, 1 px borders, restrained radii);
//   "light"   — the same look on a light palette;
//   "system"  — dark or light, as Windows apps are set to.
QtObject {
    id: theme

    // --- Look -----------------------------------------------------------------------------------
    // Plain property bound to the saved choice, so tests can switch it without touching the profile
    property string style: UiSettings.style
    readonly property bool glass: false // there is no glass look here, but the shared components of Flux ask for it
    readonly property bool light: style === "light"
                                  || (style === "system" && Application.styleHints.colorScheme === Qt.ColorScheme.Light)

    // --- Colors ---------------------------------------------------------------------------------
    // Liquid Glass brand accent (mint); the glass backdrop follows it
    property color accent: "#3EF0B0"

    // Window chrome behind everything: the title strip and the sidebar
    readonly property color bg: glass ? "#08070D" : light ? "#F4F4F5" : "#171717"
    // The content area (shadcn "background"), the inset card the pages live on
    readonly property color background: glass ? "transparent" : light ? "#FFFFFF" : "#0A0A0A"
    readonly property color card: glass ? Qt.rgba(1, 1, 1, 0.06) : light ? "#FFFFFF" : "#171717"
    readonly property color popover: glass ? "#1B1925" : light ? "#FFFFFF" : "#171717"
    readonly property color muted: glass ? Qt.rgba(1, 1, 1, 0.08) : light ? "#E4E4E7" : "#262626"
    // Hover and selected fills (shadcn "accent" / "sidebar-accent")
    readonly property color hover: glass ? Qt.rgba(1, 1, 1, 0.08) : light ? "#F0F0F2" : "#262626"
    readonly property color selected: glass ? Qt.rgba(1, 1, 1, 0.12) : light ? "#E4E4E7" : "#262626"
    readonly property color border: light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, glass ? 0.12 : 0.10)
    readonly property color input: light ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(1, 1, 1, glass ? 0.14 : 0.15)
    readonly property color inputFill: light ? Qt.rgba(0, 0, 0, 0.025) : Qt.rgba(1, 1, 1, glass ? 0 : 0.045) // input/30 over #0A0A0A
    readonly property color ring: glass ? accent : light ? "#A1A1AA" : "#737373"
    // selected text in fields
    readonly property color selection: light ? "#BFDBFE" : "#3F3F46"

    readonly property color text: glass ? "#EDEDF2" : light ? "#09090B" : "#FAFAFA"
    readonly property color textDim: glass ? Qt.rgba(1, 1, 1, 0.64) : light ? "#52525B" : "#A1A1A1"
    readonly property color textFaint: glass ? Qt.rgba(1, 1, 1, 0.56) : light ? "#71717A" : "#737373"

    readonly property color primary: glass ? accent : light ? "#18181B" : "#E5E5E5"
    readonly property color primaryText: glass ? "#08070D" : light ? "#FAFAFA" : "#171717"

    // Status colors (same meaning in every look; darker shades on the light palette)
    readonly property color download: glass ? accent : light ? "#2563EB" : "#60A5FA"   // blue-400
    readonly property color upload: glass ? "#B9A6FF" : light ? "#16A34A" : "#4ADE80"  // green-400: seeding
    readonly property color warn: glass ? "#FFB86B" : light ? "#B45309" : "#FBBF24"
    readonly property color error: glass ? "#FF7A8A" : light ? "#DC2626" : "#FF6467"
    // a share ratio past 1: the torrent has given back more than it took
    readonly property color goodRatio: glass ? "#B9A6FF" : light ? "#7C3AED" : "#A78BFA"
    // Hues for kinds of things: done well, information, and the file-type tints
    readonly property color success: light ? "#16A34A" : "#4ADE80"
    readonly property color info: light ? "#2563EB" : "#60A5FA"
    readonly property color cyan: light ? "#0891B2" : "#22D3EE"
    readonly property color violet: light ? "#7C3AED" : "#A78BFA"
    readonly property color pink: light ? "#DB2777" : "#F472B6"
    readonly property color orange: light ? "#EA580C" : "#FB923C"

    // A wash over the surface: white on the dark looks, black on the light one
    function overlay(a) {
        return light ? Qt.rgba(0, 0, 0, a) : Qt.rgba(1, 1, 1, a)
    }
    // A drop shadow, lighter on the light palette
    function shadow(a) {
        return Qt.rgba(0, 0, 0, light ? a * 0.4 : a)
    }

    // The current accent with its alpha channel replaced by `a` (0..1)
    function accentAlpha(a) {
        return Qt.rgba(accent.r, accent.g, accent.b, a)
    }
    // Any color with its alpha replaced by `a`
    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    // --- Radii ----------------------------------------------------------------------------------
    readonly property int radiusPill: 999
    readonly property int radiusPanel: glass ? 24 : 12  // panels and the content inset
    readonly property int radiusRow: glass ? 16 : 8     // list rows and menu items
    readonly property int radiusCtl: glass ? 12 : 8     // buttons and inputs (shadcn rounded-md)
    readonly property int radiusSmall: 6

    // --- Spacing: 4px grid ----------------------------------------------------------------------
    function sp(n) {
        return 4 * n
    }
    readonly property int gap: 12

    // --- Fonts ----------------------------------------------------------------------------------
    // The bundled fonts are variable: pick weights through font.weight (Regular/Medium/DemiBold/Bold)
    readonly property FontLoader fontSansLoader: FontLoader { source: "fonts/Geist-Variable.ttf" }
    readonly property FontLoader fontSansMonoLoader: FontLoader { source: "fonts/GeistMono-Variable.ttf" }
    readonly property string fontText: fontSansLoader.name
    readonly property string fontDisplay: fontSansLoader.name
    readonly property string fontMono: fontSansMonoLoader.name

    // Type scale (shadcn text-xs / text-sm / text-base, a notch denser for a desktop window)
    readonly property int textXs: 12
    readonly property int textSm: 13
    readonly property int textBase: 14
    readonly property int textTitle: glass ? 22 : 15

    // --- Motion ---------------------------------------------------------------------------------
    // Use as: easing.type: Theme.easing.type; easing.bezierCurve: Theme.easing.bezierCurve
    readonly property var easing: ({ type: Easing.BezierSpline, bezierCurve: [0.23, 1, 0.32, 1, 1, 1] })
    readonly property int durPress: 160
    readonly property int durFast: 150
    readonly property int durMed: 240
    readonly property int durSlow: 340
    // Movement across the screen (a flight, a change of folder): soft at both ends
    readonly property var glide: ({ type: Easing.BezierSpline, bezierCurve: [0.65, 0, 0.2, 1, 1, 1] })
    // Value changes of bars and gauges: long enough to read as movement, not as a jump
    readonly property int durValue: 600

    // One shared clock for every progress shimmer, so the sweeps on a list move together. It runs only
    // while some bar shimmers (UiProgress counts itself in and out), not for the life of the app.
    property int shimmerUsers: 0
    property real shimmerPhase: 0
    readonly property SequentialAnimation _shimmerClock: SequentialAnimation {
        running: theme.shimmerUsers > 0
        loops: Animation.Infinite
        NumberAnimation { target: theme; property: "shimmerPhase"; from: 0; to: 1; duration: 1600; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 400 }
    }

    // --- Accessibility: Windows settings, plain properties so tests can override them -----------
    property bool calm: UiSettings.layoutValue("calm", false)
    property bool reducedMotion: SystemPrefs.reducedMotion || calm
    property bool reducedTransparency: SystemPrefs.reducedTransparency
}
