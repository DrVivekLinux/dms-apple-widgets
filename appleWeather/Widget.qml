import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: Math.round(Theme.spacingXL * 14.2)
    property real defaultHeight: Math.round(Theme.spacingXL * 7.1)
    minWidth: Math.round(Theme.spacingXL * 6.2)
    minHeight: Math.round(Theme.spacingXL * 6.2)
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: false

    readonly property string cardStyle: root.pluginData.cardStyle ?? "sky" // "sky" | "frosted-dark" | "frosted-light"
    readonly property string layoutMode: root.pluginData.layout ?? "auto" // "auto" | "small" | "medium" | "large"
    readonly property string unitMode: root.pluginData.unit ?? "auto" // "auto" | "c" | "f"
    readonly property bool showLocationArrow: root.pluginData.showLocationArrow ?? true

    readonly property bool useF: unitMode === "f" ? true : (unitMode === "c" ? false : SettingsData.useFahrenheit)
    readonly property bool isSky: cardStyle === "sky"
    readonly property bool isLightFrosted: cardStyle === "frosted-light"
    readonly property string cardThemeMode: isLightFrosted ? "light" : "dark"

    readonly property string effectiveLayout: {
        if (layoutMode !== "auto")
            return layoutMode;
        if (width >= Theme.spacingXL * 10.8 && height >= Theme.spacingXL * 10.8)
            return "large";
        if (width >= height * 1.45 && height < Theme.spacingXL * 10.8)
            return "medium";
        return "small";
    }

    readonly property bool isWide: width >= height * 1.45
    readonly property real s: effectiveLayout === "large"
        ? Math.min(width / (Theme.spacingXL * 13.3), height / (Theme.spacingXL * 12.9))
        : (isWide
            ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
            : Math.min(width, height) / card.tokens.baseSize)
    readonly property real cardRad: Math.round((effectiveLayout === "small" ? card.tokens.smallRadius : card.tokens.mediumRadius) * s)

    readonly property var w: WeatherService.weather ?? ({})
    readonly property bool hasWeather: !!w.available
    readonly property bool weatherDisabled: !SettingsData.weatherEnabled
    readonly property int wCode: w.wCode ?? 0
    readonly property bool isDay: w.isDay !== undefined ? !!w.isDay : true
    readonly property string cityName: (w.city || WeatherService.location?.city || "Weather").trim()
    readonly property string conditionText: hasWeather ? WeatherService.getWeatherCondition(wCode) : ""
    readonly property var dailyForecast: w.forecast || []
    readonly property var hourlyForecast: w.hourlyForecast || []
    readonly property var todayForecast: dailyForecast.length > 0 ? dailyForecast[0] : null
    readonly property real currentTempNum: useF ? (w.tempF ?? 0) : (w.temp ?? 0)
    readonly property real highTempNum: todayForecast ? (useF ? todayForecast.tempMaxF : todayForecast.tempMax) : currentTempNum
    readonly property real lowTempNum: todayForecast ? (useF ? todayForecast.tempMinF : todayForecast.tempMin) : currentTempNum

    readonly property var hourlySlice: {
        if (!hasWeather || hourlyForecast.length === 0)
            return [];
        const start = (w.currentHourIndex !== null && w.currentHourIndex !== undefined && w.currentHourIndex >= 0)
            ? w.currentHourIndex
            : 0;
        const out = [];
        for (let i = 0; i < 6 && (start + i) < hourlyForecast.length; i++) {
            const h = hourlyForecast[start + i];
            out.push({
                label: i === 0 ? "Now" : shortHourLabel(h.rawTime, h.time),
                wCode: h.wCode ?? 0,
                isDay: h.isDay !== undefined ? !!h.isDay : root.isDay,
                temp: useF ? h.tempF : h.temp
            });
        }
        return out;
    }

    readonly property var dailySlice: {
        const list = dailyForecast.slice(0, 5);
        return list.map((d, idx) => ({
            label: idx === 0 ? "Today" : (d.day || ""),
            wCode: d.wCode ?? 0,
            tempMin: useF ? d.tempMinF : d.tempMin,
            tempMax: useF ? d.tempMaxF : d.tempMax,
            isToday: idx === 0
        }));
    }

    readonly property real spanMin: {
        if (dailySlice.length === 0)
            return 0;
        let mn = dailySlice[0].tempMin;
        for (let i = 1; i < dailySlice.length; i++)
            mn = Math.min(mn, dailySlice[i].tempMin);
        return mn;
    }

    readonly property real spanMax: {
        if (dailySlice.length === 0)
            return 1;
        let mx = dailySlice[0].tempMax;
        for (let i = 1; i < dailySlice.length; i++)
            mx = Math.max(mx, dailySlice[i].tempMax);
        return mx > spanMin ? mx : spanMin + 1;
    }

    readonly property color fgPrimary: isSky ? card.tokens.onOverlayText(1.0) : card.tokens.textPrimary(cardThemeMode)
    readonly property color fgSecondary: isSky ? card.tokens.onOverlayText(0.85) : card.tokens.textSecondary(cardThemeMode)
    readonly property color fgMuted: isSky ? card.tokens.onOverlayText(0.65) : card.tokens.textTertiary(cardThemeMode)
    readonly property color dividerColor: isSky ? card.tokens.onOverlayText(0.16) : card.tokens.innerHairline(cardThemeMode)
    readonly property color trackColor: isSky ? card.tokens.overlayScrim(0.22) : card.tokens.subtleFill(cardThemeMode, 0.16)
    readonly property var skyColors: skyGradientFor(wCode, isDay)

    property bool refreshingPulse: false

    Component.onCompleted: WeatherService.addRef()
    Component.onDestruction: WeatherService.removeRef()

    // Sky gradients composed dynamically from DMS Theme hues
    function skyGradientFor(code, day) {
        const deepNight = Qt.darker(Theme.info, 3.2);
        if (!hasWeather)
            return [Qt.darker(Theme.info, 1.25), Qt.lighter(Theme.info, 1.15)];
        if (code === 95 || code === 96 || code === 99)
            return [Qt.darker(Theme.surfaceContainerHigh, 1.6), Theme.surfaceContainerHighest];
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return [Qt.darker(Theme.info, 2.0), Qt.darker(Theme.info, 1.35)];
        if ((code >= 71 && code <= 77) || code === 85 || code === 86 || code === 45 || code === 48)
            return [Theme.outline, Qt.lighter(Theme.outline, 1.28)];
        if (code === 3)
            return day
                ? [Qt.darker(Theme.outline, 1.35), Theme.outline]
                : [Qt.darker(Theme.surfaceContainer, 1.25), Theme.surfaceContainerHigh];
        if (code === 2)
            return day
                ? [Qt.darker(Theme.info, 1.35), Qt.lighter(Theme.info, 1.10)]
                : [deepNight, Qt.darker(Theme.info, 2.1)];
        return day
            ? [Qt.darker(Theme.info, 1.2), Qt.lighter(Theme.info, 1.25)]
            : [deepNight, Qt.darker(Theme.info, 1.9)];
    }

    function shortHourLabel(rawTime, fallback) {
        if (rawTime) {
            const d = new Date(rawTime);
            if (!isNaN(d.getTime())) {
                const h = d.getHours();
                if (SettingsData.use24HourClock)
                    return (h < 10 ? "0" + h : String(h));
                const h12 = h % 12 === 0 ? 12 : h % 12;
                return h12 + (h < 12 ? "AM" : "PM");
            }
        }
        return fallback || "";
    }

    function barColorForTemp(temp) {
        const c = useF ? (temp - 32) * 5 / 9 : temp;
        if (c <= 14)
            return Theme.info;
        if (c <= 22)
            return Theme.success;
        if (c <= 28)
            return card.tokens.yellow;
        if (c <= 34)
            return Theme.warning;
        return Theme.error;
    }

    function triggerRefresh() {
        root.refreshingPulse = true;
        pulseResetTimer.restart();
        WeatherService.forceRefresh();
    }

    Timer {
        id: pulseResetTimer
        interval: 360
        repeat: false
        onTriggered: root.refreshingPulse = false
    }

    component WeatherGlyph: Item {
        id: wg
        property int code: 0
        property bool day: true
        property real iconSize: Theme.iconSizeSmall

        width: iconSize
        height: iconSize

        readonly property bool isPartly: code === 2
        readonly property bool isClear: code === 0 || code === 1
        readonly property bool isRain: (code >= 51 && code <= 67) || (code >= 80 && code <= 82)
        readonly property bool isThunder: code === 95 || code === 96 || code === 99
        readonly property bool isSnow: (code >= 71 && code <= 77) || code === 85 || code === 86

        DIcon {
            visible: wg.isPartly
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: -Math.round(wg.iconSize * 0.04)
            anchors.topMargin: -Math.round(wg.iconSize * 0.06)
            name: wg.day ? "wb_sunny" : "dark_mode"
            size: Math.round(wg.iconSize * 0.62)
            filled: true
            color: wg.day ? card.tokens.yellow : card.tokens.onOverlayText(0.88)
        }

        DIcon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: wg.isPartly ? Math.round(wg.iconSize * 0.1) : 0
            name: wg.isPartly ? "cloud" : WeatherService.getWeatherIcon(wg.code, wg.day)
            size: wg.isPartly ? Math.round(wg.iconSize * 0.84) : wg.iconSize
            filled: true
            color: wg.isPartly
                ? root.fgPrimary
                : (wg.isClear
                    ? (wg.day ? card.tokens.yellow : root.fgSecondary)
                    : (wg.isRain ? Theme.info : (wg.isThunder ? card.tokens.yellow : (wg.isSnow ? root.fgPrimary : root.fgSecondary))))
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.cardThemeMode
        scaleFactor: root.s
        cardRadius: root.cardRad
        borderColor: root.isSky ? card.tokens.onOverlayText(0.16) : card.tokens.cardBorder(root.cardThemeMode)

        Rectangle {
            anchors.fill: parent
            visible: root.isSky
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: root.skyColors[0] }
                GradientStop { position: 1.0; color: root.skyColors[1] }
            }
        }

        Item {
            anchors.fill: parent
            opacity: root.refreshingPulse ? 0.58 : 1.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 240
                    easing.type: Easing.InOutQuad
                }
            }

            Column {
                visible: !root.hasWeather
                anchors.centerIn: parent
                width: parent.width - card.tokens.space(Theme.spacingXL * 1.15, root.s)
                spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                DIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: root.weatherDisabled ? "cloud_off" : "partly_cloudy_day"
                    size: card.tokens.iconPx(Theme.iconSizeLarge, root.s, 1.12)
                    filled: true
                    color: root.fgSecondary
                }

                StyledText {
                    width: parent.width
                    text: root.weatherDisabled
                        ? "Enable Weather in DMS Settings"
                        : "Loading weather…"
                    color: root.fgPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }

            Loader {
                visible: root.hasWeather
                anchors.fill: parent
                sourceComponent: {
                    switch (root.effectiveLayout) {
                    case "medium":
                        return mediumLayout;
                    case "large":
                        return largeLayout;
                    default:
                        return smallLayout;
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onDoubleClicked: root.triggerRefresh()
        }
    }

    Component {
        id: summaryPills

        Row {
            id: pillsRow
            spacing: card.tokens.space(Theme.spacingS, root.s)
            readonly property real pillW: Math.floor((width - spacing * 3) / 4)

            Repeater {
                model: [
                    { label: "FEELS", val: Math.round(root.useF ? (root.w.feelsLikeF ?? 0) : (root.w.feelsLike ?? 0)) + "°" },
                    { label: "HUMID", val: (root.w.humidity !== null && root.w.humidity !== undefined) ? (root.w.humidity + "%") : "--" },
                    { label: "WIND", val: (root.w.wind !== null && root.w.wind !== undefined) ? (WeatherService.formatSpeed(root.w.wind, false) + (root.useF ? " mph" : (SettingsData.windSpeedUnit === "ms" ? " m/s" : " km/h"))) : "--" },
                    { label: "UV", val: (root.w.uv !== null && root.w.uv !== undefined) ? Math.round(root.w.uv).toString() : "--" }
                ]

                Column {
                    required property var modelData
                    width: pillsRow.pillW
                    spacing: Theme.spacingXXS

                    StyledText {
                        width: parent.width
                        text: modelData.label
                        color: root.fgMuted
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.9)
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                    }

                    StyledText {
                        width: parent.width
                        text: modelData.val
                        color: root.fgPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.04)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Component {
        id: hourlyStrip

        Row {
            id: hRow
            readonly property real colW: width / Math.max(1, root.hourlySlice.length)

            Repeater {
                model: root.hourlySlice

                Column {
                    id: hCol
                    required property var modelData
                    width: hRow.colW
                    spacing: card.tokens.space(Theme.spacingXS, root.s)

                    StyledText {
                        width: parent.width
                        text: hCol.modelData.label
                        color: hCol.modelData.label === "Now" ? root.fgPrimary : root.fgSecondary
                        font.family: card.tokens.fontText
                        font.weight: hCol.modelData.label === "Now" ? Theme.fontWeightBold : Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                    }

                    WeatherGlyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        code: hCol.modelData.wCode
                        day: hCol.modelData.isDay
                        iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.0)
                    }

                    StyledText {
                        width: parent.width
                        text: hCol.modelData.temp + "°"
                        color: root.fgPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 0.96)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }

    // Layout 1: Small (1x1)
    Component {
        id: smallLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingL * 0.94, root.s)

            Column {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                Row {
                    width: parent.width
                    spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

                    StyledText {
                        id: smallCity
                        text: root.cityName
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.04)
                        width: Math.min(implicitWidth, parent.width - (root.showLocationArrow ? card.tokens.space(Theme.spacingL, root.s) : 0))
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }

                    DIcon {
                        visible: root.showLocationArrow
                        anchors.verticalCenter: smallCity.verticalCenter
                        name: "near_me"
                        size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.75)
                        filled: true
                        color: root.fgPrimary
                    }
                }

                StyledText {
                    width: parent.width
                    text: root.currentTempNum + "°"
                    color: root.fgPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Light
                    font.pixelSize: Math.max(Theme.fontSizeXXLarge * 1.25, Math.round(Theme.fontSizeXXLarge * 1.78 * root.s))
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.NoWrap
                    topPadding: -card.tokens.space(Theme.spacingXS * 0.75, root.s)
                }
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                WeatherGlyph {
                    code: root.wCode
                    day: root.isDay
                    iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.0)
                }

                StyledText {
                    width: parent.width
                    text: root.conditionText
                    color: root.fgPrimary
                    font.family: card.tokens.fontText
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.98)
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                StyledText {
                    width: parent.width
                    text: "H:" + root.highTempNum + "°  L:" + root.lowTempNum + "°"
                    color: root.fgSecondary
                    font.family: card.tokens.fontText
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.94)
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
            }
        }
    }

    // Layout 2: Medium (2x1)
    Component {
        id: mediumLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingL * 0.94, root.s)

            Item {
                id: medHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(Theme.spacingXL * 2.58 * root.s)

                Column {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: parent.width * 0.52
                    spacing: 0

                    Row {
                        width: parent.width
                        spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

                        StyledText {
                            id: medCity
                            text: root.cityName
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.04)
                            width: Math.min(implicitWidth, parent.width - (root.showLocationArrow ? card.tokens.space(Theme.spacingL, root.s) : 0))
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        DIcon {
                            visible: root.showLocationArrow
                            anchors.verticalCenter: medCity.verticalCenter
                            name: "near_me"
                            size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.75)
                            filled: true
                            color: root.fgPrimary
                        }
                    }

                    StyledText {
                        text: root.currentTempNum + "°"
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Light
                        font.pixelSize: Math.max(Theme.fontSizeXXLarge * 1.15, Math.round(Theme.fontSizeXXLarge * 1.56 * root.s))
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        topPadding: -card.tokens.space(Theme.spacingXS, root.s)
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: parent.width * 0.45
                    spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                    WeatherGlyph {
                        anchors.right: parent.right
                        code: root.wCode
                        day: root.isDay
                        iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.1)
                    }

                    StyledText {
                        width: parent.width
                        text: root.conditionText
                        color: root.fgPrimary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.98)
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }

                    StyledText {
                        width: parent.width
                        text: "H:" + root.highTempNum + "°  L:" + root.lowTempNum + "°"
                        color: root.fgSecondary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.94)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }

            Rectangle {
                id: medDivider
                anchors.top: medHeader.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(1, Math.round(Theme.spacingXXS / 2))
                color: root.dividerColor
            }

            Loader {
                anchors.top: medDivider.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS * 1.12, root.s)
                sourceComponent: root.hourlySlice.length > 0 ? hourlyStrip : summaryPills
            }
        }
    }

    // Layout 3: Large (2x2)
    Component {
        id: largeLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingL, root.s)

            Item {
                id: lgHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(Theme.spacingXL * 2.58 * root.s)

                Column {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: parent.width * 0.52

                    Row {
                        width: parent.width
                        spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

                        StyledText {
                            id: lgCity
                            text: root.cityName
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.07)
                            width: Math.min(implicitWidth, parent.width - (root.showLocationArrow ? card.tokens.space(Theme.spacingL, root.s) : 0))
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        DIcon {
                            visible: root.showLocationArrow
                            anchors.verticalCenter: lgCity.verticalCenter
                            name: "near_me"
                            size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.75)
                            filled: true
                            color: root.fgPrimary
                        }
                    }

                    StyledText {
                        text: root.currentTempNum + "°"
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Light
                        font.pixelSize: Math.max(Theme.fontSizeXXLarge * 1.15, Math.round(Theme.fontSizeXXLarge * 1.56 * root.s))
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        topPadding: -card.tokens.space(Theme.spacingXS, root.s)
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: parent.width * 0.45
                    spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                    WeatherGlyph {
                        anchors.right: parent.right
                        code: root.wCode
                        day: root.isDay
                        iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.1)
                    }

                    StyledText {
                        width: parent.width
                        text: root.conditionText
                        color: root.fgPrimary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.98)
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }

                    StyledText {
                        width: parent.width
                        text: "H:" + root.highTempNum + "°  L:" + root.lowTempNum + "°"
                        color: root.fgSecondary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.94)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }

            Rectangle {
                id: lgDiv1
                anchors.top: lgHeader.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(1, Math.round(Theme.spacingXXS / 2))
                color: root.dividerColor
            }

            Loader {
                id: lgHourly
                anchors.top: lgDiv1.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS * 1.12, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(Theme.spacingXL * 2.33 * root.s)
                sourceComponent: root.hourlySlice.length > 0 ? hourlyStrip : summaryPills
            }

            Rectangle {
                id: lgDiv2
                anchors.top: lgHourly.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(1, Math.round(Theme.spacingXXS / 2))
                color: root.dividerColor
            }

            Column {
                id: dailyCol
                anchors.top: lgDiv2.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 0

                readonly property real rowH: Math.max(Theme.iconSizeMedium, height / Math.max(1, root.dailySlice.length))

                Repeater {
                    model: root.dailySlice

                    Item {
                        id: dRow
                        required property var modelData
                        width: dailyCol.width
                        height: dailyCol.rowH

                        readonly property real span: root.spanMax - root.spanMin
                        readonly property real startFrac: Math.max(0, Math.min(1, (modelData.tempMin - root.spanMin) / span))
                        readonly property real endFrac: Math.max(startFrac + 0.06, Math.min(1, (modelData.tempMax - root.spanMin) / span))
                        readonly property real curFrac: Math.max(0, Math.min(1, (root.currentTempNum - root.spanMin) / span))

                        StyledText {
                            id: dLabel
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(Theme.spacingXL * 2 * root.s)
                            text: dRow.modelData.label
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: dRow.modelData.isToday ? Theme.fontWeightBold : Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.02)
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        WeatherGlyph {
                            id: dIcon
                            anchors.left: dLabel.right
                            anchors.leftMargin: card.tokens.space(Theme.spacingXS, root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            code: dRow.modelData.wCode
                            day: true
                            iconSize: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 1.06)
                        }

                        StyledText {
                            id: dLow
                            anchors.left: dIcon.right
                            anchors.leftMargin: card.tokens.space(Theme.spacingS * 1.25, root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(Theme.spacingXL * 1.15 * root.s)
                            text: dRow.modelData.tempMin + "°"
                            color: root.fgSecondary
                            font.family: card.tokens.fontRounded
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.NoWrap
                            horizontalAlignment: Text.AlignRight
                        }

                        Item {
                            id: barTrack
                            anchors.left: dLow.right
                            anchors.leftMargin: card.tokens.space(Theme.spacingS, root.s)
                            anchors.right: dHigh.left
                            anchors.rightMargin: card.tokens.space(Theme.spacingS, root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            height: Math.max(Theme.spacingXS, Math.round(Theme.spacingXS * 1.25 * root.s))

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: root.trackColor
                                antialiasing: true
                            }

                            Rectangle {
                                x: barTrack.width * dRow.startFrac
                                width: Math.max(barTrack.height, barTrack.width * (dRow.endFrac - dRow.startFrac))
                                height: barTrack.height
                                radius: height / 2
                                antialiasing: true
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: root.barColorForTemp(dRow.modelData.tempMin) }
                                    GradientStop { position: 1.0; color: root.barColorForTemp(dRow.modelData.tempMax) }
                                }
                            }

                            Rectangle {
                                visible: dRow.modelData.isToday
                                x: Math.max(0, Math.min(barTrack.width - width, barTrack.width * dRow.curFrac - width / 2))
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(Theme.spacingS * 0.75, Math.round(Theme.spacingS * 0.94 * root.s))
                                height: width
                                radius: width / 2
                                color: card.tokens.onOverlayText(1.0)
                                border.width: Math.max(1, Math.round(Theme.spacingXXS / 2))
                                border.color: card.tokens.overlayScrim(0.30)
                                antialiasing: true
                            }
                        }

                        StyledText {
                            id: dHigh
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(Theme.spacingXL * 1.15 * root.s)
                            text: dRow.modelData.tempMax + "°"
                            color: root.fgPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Theme.fontWeightBold
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.NoWrap
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }
    }
}
