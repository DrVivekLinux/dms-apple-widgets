import QtQuick

QtObject {
    id: root

    // Dark palette
    readonly property color darkCardBg: "#D91C1C1E"
    readonly property color darkElevatedBg: "#E62C2C2E"
    readonly property color darkCardBorder: "#26FFFFFF"
    readonly property color darkInnerHairline: "#14FFFFFF"
    readonly property color darkTextPrimary: "#FFFFFF"
    readonly property color darkTextSecondary: "#99EBEBF5"
    readonly property color darkTextTertiary: "#4DEBEBF5"

    // Light palette
    readonly property color lightCardBg: "#EBF5F5F7"
    readonly property color lightElevatedBg: "#FFFFFFFF"
    readonly property color lightCardBorder: "#1F000000"
    readonly property color lightInnerHairline: "#0F000000"
    readonly property color lightTextPrimary: "#000000"
    readonly property color lightTextSecondary: "#993C3C43"
    readonly property color lightTextTertiary: "#4D3C3C43"

    // Apple system accents
    readonly property color red: "#FF453A"
    readonly property color orange: "#FF9F0A"
    readonly property color yellow: "#FFD60A"
    readonly property color green: "#30D158"
    readonly property color blue: "#0A84FF"
    readonly property color musicPink: "#FA243C"

    // Installed SF Pro font families with clean fallback when not installed (no Apple fonts bundled)
    readonly property var _installedFonts: Qt.fontFamilies()
    readonly property string _fallbackSans: _installedFonts.indexOf("Inter") !== -1 ? "Inter" : "sans-serif"
    readonly property string fontDisplay: _installedFonts.indexOf("SF Pro Display") !== -1 ? "SF Pro Display" : _fallbackSans
    readonly property string fontText: _installedFonts.indexOf("SF Pro Text") !== -1 ? "SF Pro Text" : _fallbackSans
    readonly property string fontRounded: _installedFonts.indexOf("SF Pro Rounded") !== -1 ? "SF Pro Rounded" : _fallbackSans

    // Base Apple widget geometry tokens
    readonly property real baseSize: 170
    readonly property real smallRadius: 24
    readonly property real mediumRadius: 26

    function cardBg(mode) {
        return mode === "light" ? lightCardBg : darkCardBg;
    }

    function elevatedBg(mode) {
        return mode === "light" ? lightElevatedBg : darkElevatedBg;
    }

    function cardBorder(mode) {
        return mode === "light" ? lightCardBorder : darkCardBorder;
    }

    function innerHairline(mode) {
        return mode === "light" ? lightInnerHairline : darkInnerHairline;
    }

    function textPrimary(mode) {
        return mode === "light" ? lightTextPrimary : darkTextPrimary;
    }

    function textSecondary(mode) {
        return mode === "light" ? lightTextSecondary : darkTextSecondary;
    }

    function textTertiary(mode) {
        return mode === "light" ? lightTextTertiary : darkTextTertiary;
    }
}
