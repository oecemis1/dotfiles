import QtQuick

QtObject {
    readonly property ColorScheme colorScheme: ColorScheme {}

    readonly property color accent: colorScheme.accent
    readonly property color text: "#f8f9ff"
    readonly property color secondaryText: colorScheme.text
    readonly property color danger: colorScheme.red

    readonly property color sheet: "#50000000"
    readonly property color sheetBorder: "transparent"
    readonly property color control: Qt.alpha(accent, 0x14 / 255)
    readonly property color controlBorder: "transparent"
    readonly property color controlHover: Qt.alpha(colorScheme.crust, 0x40 / 255)
    readonly property color controlActive: Qt.alpha(accent, 0x7a / 255)
    readonly property color controlActiveHover: accent
    readonly property color footer: Qt.alpha(accent, 0x0f / 255)
    readonly property color sliderTrack: "#2effffff"
    readonly property color sliderActive: "#f2f8f9ff"
    readonly property color sliderThumb: "#fff8f9ff"
    readonly property color sliderThumbPressed: "#18ffffff"
    readonly property color sliderThumbEdge: "#70ffffff"

    readonly property int panelWidth: 400
    readonly property int panelHeight: 940
    readonly property int panelTopMargin: 48
    readonly property int panelRightMargin: 16
    readonly property int panelShadowExtent: 8
    readonly property int outerPadding: 12
    readonly property int spacing: 8
    readonly property int sheetRadius: 24
    readonly property int controlRadius: 18
    readonly property int tileHeight: 64
    readonly property int stripHeight: 52
    readonly property int sliderCardHeight: 82
    readonly property int sliderThumbWidth: 24
    readonly property int sliderThumbHeight: 18
    readonly property int pressDuration: 120
    readonly property int thumbHoverDuration: 140
    readonly property int panelDuration: 250
    readonly property int menuDuration: 300
    readonly property int passwordDuration: 200
    readonly property int unmountDelay: 200
    readonly property int hoverDuration: 120

    readonly property string textFont: "SF Pro Text"
    readonly property string iconFont: "MonaspiceNe Nerd Font Mono"
}
