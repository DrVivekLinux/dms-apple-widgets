import QtQuick
import qs.Common

QtObject {
    id: root

    // Typography (strictly from DMS Theme)
    readonly property string fontDisplay: Theme.fontFamily
    readonly property string fontText: Theme.fontFamily
    readonly property string fontRounded: Theme.fontFamily

    // Base widget reference metrics derived from Theme spacing & radius tokens
    readonly property real baseSize: Theme.spacingXL * 7
    readonly property real smallRadius: Theme.cornerRadiusXL
    readonly property real mediumRadius: Theme.cornerRadiusXXL

    // Semantic accents mapped directly from DMS Theme
    readonly property color red: Theme.error
    readonly property color orange: Theme.warning
    readonly property color yellow: Qt.lighter(Theme.warning, 1.18)
    readonly property color green: Theme.success
    readonly property color blue: Theme.info
    readonly property color purple: Theme.tertiary
    readonly property color musicPink: Theme.tertiary
    readonly property color primary: Theme.primary
    readonly property color secondary: Theme.secondary

    function isDarkMode(mode) {
        if (mode === "light")
            return false;
        if (mode === "dark")
            return true;
        return !Theme.isLightMode;
    }

    function cardBg(mode) {
        if (isDarkMode(mode))
            return Theme.withAlpha(Theme.isLightMode ? Theme.surfaceText : Theme.surfaceContainer, 0.85);
        return Theme.withAlpha(Theme.isLightMode ? Theme.surfaceBright : Theme.surfaceText, 0.92);
    }

    function elevatedBg(mode) {
        if (isDarkMode(mode))
            return Theme.withAlpha(Theme.isLightMode ? Qt.lighter(Theme.surfaceText, 1.25) : Theme.surfaceContainerHigh, 0.90);
        return Theme.withAlpha(Theme.isLightMode ? Theme.surfaceBright : Theme.surfaceText, 0.98);
    }

    function cardBorder(mode) {
        return isDarkMode(mode)
            ? Theme.withAlpha(Theme.isLightMode ? Theme.surfaceBright : Theme.surfaceText, 0.16)
            : Theme.withAlpha(Theme.isLightMode ? Theme.surfaceText : Theme.background, 0.14);
    }

    function innerHairline(mode) {
        return isDarkMode(mode)
            ? Theme.withAlpha(Theme.isLightMode ? Theme.surfaceBright : Theme.surfaceText, 0.09)
            : Theme.withAlpha(Theme.isLightMode ? Theme.surfaceText : Theme.background, 0.09);
    }

    function textPrimary(mode) {
        if (isDarkMode(mode))
            return Theme.isLightMode ? Theme.surfaceBright : Theme.surfaceText;
        return Theme.isLightMode ? Theme.surfaceText : Theme.background;
    }

    function textSecondary(mode) {
        return Theme.withAlpha(textPrimary(mode), 0.65);
    }

    function textTertiary(mode) {
        return Theme.withAlpha(textPrimary(mode), 0.38);
    }

    function subtleFill(mode, alpha) {
        return Theme.withAlpha(textPrimary(mode), alpha);
    }

    function overlayScrim(alpha) {
        return Theme.withAlpha(Theme.isLightMode ? Theme.surfaceText : Theme.background, alpha);
    }

    function onOverlayText(alpha) {
        const base = Theme.isLightMode ? Theme.surfaceBright : Theme.surfaceText;
        return alpha !== undefined ? Theme.withAlpha(base, alpha) : base;
    }

    // Scaled metrics derived from Theme tokens
    function fontPx(themeBase, scale, factor) {
        return Math.max(Theme.fontSizeXSmall - Theme.spacingXXS, Math.round(themeBase * (factor ?? 1.0) * scale));
    }

    function space(themeSpacing, scale) {
        return Math.round(themeSpacing * scale);
    }

    function iconPx(themeIcon, scale, factor) {
        return Math.max(Theme.iconSizeSmall - Theme.spacingS, Math.round(themeIcon * (factor ?? 1.0) * scale));
    }
}
