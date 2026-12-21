import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: 340
    property real defaultHeight: 170
    minWidth: 150
    minHeight: 150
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
        if (width >= 260 && height >= 260)
            return "large";
        if (width >= height * 1.45 && height < 260)
            return "medium";
        return "small";
    }

    readonly property bool isWide: width >= height * 1.45
    readonly property real s: effectiveLayout === "large"
        ? Math.min(width / 320, height / 310)
        : (isWide
            ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
            : Math.min(width, height) / card.tokens.baseSize)
    readonly property real cardRad: Math.round((effectiveLayout === "small" ? card.tokens.smallRadius : card.tokens.mediumRadius) * s)

    // WeatherService bindings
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

    // Palette
    readonly property color fgPrimary: isSky ? "#FFFFFF" : card.tokens.textPrimary(cardThemeMode)
    readonly property color fgSecondary: isSky ? "#D9FFFFFF" : card.tokens.textSecondary(cardThemeMode)
    readonly property color fgMuted: isSky ? "#A6FFFFFF" : card.tokens.textTertiary(cardThemeMode)
    readonly property color dividerColor: isSky ? "#24FFFFFF" : card.tokens.innerHairline(cardThemeMode)
    readonly property color trackColor: isSky ? "#33000000" : (isLightFrosted ? "#1F000000" : "#2EFFFFFF")
    readonly property var skyColors: skyGradientFor(wCode, isDay)

    property bool refreshingPulse: false

    Component.onCompleted: WeatherService.addRef()
    Component.onDestruction: WeatherService.removeRef()

    function skyGradientFor(code, day) {
        if (!hasWeather)
            return ["#1867C0", "#4DA3E8"];
        if (code === 95 || code === 96 || code === 99)
            return ["#18202E", "#313F54"]; // Thunderstorm
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return ["#2A3B4F", "#485E75"]; // Rain / Drizzle
        if ((code >= 71 && code <= 77) || code === 85 || code === 86 || code === 45 || code === 48)
            return ["#59718A", "#8EA7BF"]; // Snow / Fog
        if (code === 3)
            return day ? ["#485666", "#6B7B8C"] : ["#1A2230", "#2F3C4E"]; // Overcast
        if (code === 2)
            return day ? ["#2C6BA3", "#6C9BC5"] : ["#1A2230", "#2F3C4E"]; // Partly cloudy
        return day ? ["#1867C0", "#4DA3E8"] : ["#0B142C", "#1E325C"]; // Clear
    }

    function iconTintFor(code, day) {
        if (code === 95 || code === 96 || code === 99)
            return "#FFD60A";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return "#64D2FF";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "#E5F4FF";
        if (code === 0 || code === 1)
            return day ? "#FFD60A" : "#D6E2FF";
        if (code === 2)
            return day ? "#FFE066" : "#DCE6F7";
        return "#EBEBF5";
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
        if (c <= 5)
            return "#5AC8FA";
        if (c <= 14)
            return "#64D2FF";
        if (c <= 22)
            return "#30D158";
        if (c <= 28)
            return "#FFD60A";
        if (c <= 34)
            return "#FF9F0A";
        return "#FF453A";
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

    // Reusable multi-tone weather glyph (uses WeatherService.getWeatherIcon)
    component WeatherGlyph: Item {
        id: wg
        property int code: 0
        property bool day: true
        property real iconSize: 18

        width: iconSize
        height: iconSize

        readonly property bool isPartly: code === 2
        readonly property bool isClear: code === 0 || code === 1
        readonly property bool isRain: (code >= 51 && code <= 67) || (code >= 80 && code <= 82)
        readonly property bool isThunder: code === 95 || code === 96 || code === 99
        readonly property bool isSnow: (code >= 71 && code <= 77) || code === 85 || code === 86

        // Warm sun/moon accent behind partly-cloudy cloud
        DIcon {
            visible: wg.isPartly
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: -Math.round(wg.iconSize * 0.04)
            anchors.topMargin: -Math.round(wg.iconSize * 0.06)
            name: wg.day ? "wb_sunny" : "dark_mode"
            size: Math.round(wg.iconSize * 0.62)
            filled: true
            color: wg.day ? "#FFD60A" : "#DCE6F7"
        }

        DIcon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: wg.isPartly ? Math.round(wg.iconSize * 0.1) : 0
            name: wg.isPartly ? "cloud" : WeatherService.getWeatherIcon(wg.code, wg.day)
            size: wg.isPartly ? Math.round(wg.iconSize * 0.84) : wg.iconSize
            filled: true
            color: wg.isPartly
                ? "#F5FFFFFF"
                : (wg.isClear
                    ? (wg.day ? "#FFD60A" : "#D6E2FF")
                    : (wg.isRain ? "#64D2FF" : (wg.isThunder ? "#FFD60A" : (wg.isSnow ? "#E5F4FF" : "#F0F2F7"))))
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.cardThemeMode
        scaleFactor: root.s
        cardRadius: root.cardRad
        borderColor: root.isSky ? "#29FFFFFF" : card.tokens.cardBorder(root.cardThemeMode)

        // Apple Weather dynamic sky gradient
        Rectangle {
            anchors.fill: parent
            visible: root.isSky
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: root.skyColors[0] }
                GradientStop { position: 1.0; color: root.skyColors[1] }
            }
        }

        // Subtle refresh fade pulse
        Item {
            anchors.fill: parent
            opacity: root.refreshingPulse ? 0.58 : 1.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 240
                    easing.type: Easing.InOutQuad
                }
            }

            // Empty / unconfigured state
            Column {
                visible: !root.hasWeather
                anchors.centerIn: parent
                width: parent.width - Math.round(28 * root.s)
                spacing: Math.round(6 * root.s)

                DIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: root.weatherDisabled ? "cloud_off" : "partly_cloudy_day"
                    size: Math.max(26, Math.round(36 * root.s))
                    filled: true
                    color: root.fgSecondary
                }

                Text {
                    width: parent.width
                    text: root.weatherDisabled
                        ? "Enable Weather in DMS Settings"
                        : "Loading weather…"
                    color: root.fgPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.max(10, Math.round(12 * root.s))
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }

            // Active weather layout switcher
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

        // Double-click to manually refresh weather
        MouseArea {
            anchors.fill: parent
            onDoubleClicked: root.triggerRefresh()
        }
    }

    // Reusable summary pills fallback when hourly data is unavailable
    Component {
        id: summaryPills

        Row {
            id: pillsRow
            spacing: Math.round(8 * root.s)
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
                    spacing: 2

                    Text {
                        width: parent.width
                        text: modelData.label
                        color: root.fgMuted
                        font.family: card.tokens.fontText
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(8, Math.round(9 * root.s))
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Text {
                        width: parent.width
                        text: modelData.val
                        color: root.fgPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(10.5, Math.round(12.5 * root.s))
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // Reusable 6-column hourly forecast strip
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
                    spacing: Math.round(4 * root.s)

                    Text {
                        width: parent.width
                        text: hCol.modelData.label
                        color: hCol.modelData.label === "Now" ? root.fgPrimary : root.fgSecondary
                        font.family: card.tokens.fontText
                        font.weight: hCol.modelData.label === "Now" ? Font.Bold : Font.Medium
                        font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: Text.AlignHCenter
                    }

                    WeatherGlyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        code: hCol.modelData.wCode
                        day: hCol.modelData.isDay
                        iconSize: Math.max(16, Math.round(20 * root.s))
                    }

                    Text {
                        width: parent.width
                        text: hCol.modelData.temp + "°"
                        color: root.fgPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(11, Math.round(13.5 * root.s))
                        font.features: ({ "tnum": 1 })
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
            anchors.margins: Math.round(15 * root.s)

            Column {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                Row {
                    width: parent.width
                    spacing: Math.round(3 * root.s)

                    Text {
                        id: smallCity
                        text: root.cityName
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(12, Math.round(14.5 * root.s))
                        width: Math.min(implicitWidth, parent.width - (root.showLocationArrow ? Math.round(15 * root.s) : 0))
                        elide: Text.ElideRight
                    }

                    DIcon {
                        visible: root.showLocationArrow
                        anchors.verticalCenter: smallCity.verticalCenter
                        name: "near_me"
                        size: Math.max(10, Math.round(12 * root.s))
                        filled: true
                        color: root.fgPrimary
                    }
                }

                Text {
                    width: parent.width
                    text: root.currentTempNum + "°"
                    color: root.fgPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Light
                    font.pixelSize: Math.max(36, Math.round(50 * root.s))
                    font.features: ({ "tnum": 1 })
                    topPadding: -Math.round(3 * root.s)
                }
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Math.max(1, Math.round(2 * root.s))

                WeatherGlyph {
                    code: root.wCode
                    day: root.isDay
                    iconSize: Math.max(17, Math.round(20 * root.s))
                }

                Text {
                    width: parent.width
                    text: root.conditionText
                    color: root.fgPrimary
                    font.family: card.tokens.fontText
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.max(10, Math.round(11.8 * root.s))
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    width: parent.width
                    text: "H:" + root.highTempNum + "°  L:" + root.lowTempNum + "°"
                    color: root.fgSecondary
                    font.family: card.tokens.fontText
                    font.weight: Font.Medium
                    font.pixelSize: Math.max(9.5, Math.round(11.2 * root.s))
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }
    }

    // Layout 2: Medium (2x1) — header + 6-hour forecast strip
    Component {
        id: mediumLayout

        Item {
            anchors.fill: parent
            anchors.margins: Math.round(15 * root.s)

            // Top header
            Item {
                id: medHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(62 * root.s)

                Column {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: parent.width * 0.52
                    spacing: 0

                    Row {
                        width: parent.width
                        spacing: Math.round(3 * root.s)

                        Text {
                            id: medCity
                            text: root.cityName
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(12, Math.round(14.5 * root.s))
                            width: Math.min(implicitWidth, parent.width - (root.showLocationArrow ? Math.round(15 * root.s) : 0))
                            elide: Text.ElideRight
                        }

                        DIcon {
                            visible: root.showLocationArrow
                            anchors.verticalCenter: medCity.verticalCenter
                            name: "near_me"
                            size: Math.max(10, Math.round(12 * root.s))
                            filled: true
                            color: root.fgPrimary
                        }
                    }

                    Text {
                        text: root.currentTempNum + "°"
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Light
                        font.pixelSize: Math.max(32, Math.round(44 * root.s))
                        font.features: ({ "tnum": 1 })
                        topPadding: -Math.round(4 * root.s)
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: parent.width * 0.45
                    spacing: Math.max(1, Math.round(2 * root.s))

                    WeatherGlyph {
                        anchors.right: parent.right
                        code: root.wCode
                        day: root.isDay
                        iconSize: Math.max(18, Math.round(22 * root.s))
                    }

                    Text {
                        width: parent.width
                        text: root.conditionText
                        color: root.fgPrimary
                        font.family: card.tokens.fontText
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(10, Math.round(11.8 * root.s))
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: "H:" + root.highTempNum + "°  L:" + root.lowTempNum + "°"
                        color: root.fgSecondary
                        font.family: card.tokens.fontText
                        font.weight: Font.Medium
                        font.pixelSize: Math.max(9.5, Math.round(11.2 * root.s))
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }

            Rectangle {
                id: medDivider
                anchors.top: medHeader.bottom
                anchors.topMargin: Math.round(6 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.dividerColor
            }

            Loader {
                anchors.top: medDivider.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.topMargin: Math.round(9 * root.s)
                sourceComponent: root.hourlySlice.length > 0 ? hourlyStrip : summaryPills
            }
        }
    }

    // Layout 3: Large (2x2) — header + hourly strip + 5-day forecast with gradient range bars
    Component {
        id: largeLayout

        Item {
            anchors.fill: parent
            anchors.margins: Math.round(16 * root.s)

            // Header
            Item {
                id: lgHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(62 * root.s)

                Column {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: parent.width * 0.52

                    Row {
                        width: parent.width
                        spacing: Math.round(3 * root.s)

                        Text {
                            id: lgCity
                            text: root.cityName
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(13, Math.round(15 * root.s))
                            width: Math.min(implicitWidth, parent.width - (root.showLocationArrow ? Math.round(15 * root.s) : 0))
                            elide: Text.ElideRight
                        }

                        DIcon {
                            visible: root.showLocationArrow
                            anchors.verticalCenter: lgCity.verticalCenter
                            name: "near_me"
                            size: Math.max(10, Math.round(12 * root.s))
                            filled: true
                            color: root.fgPrimary
                        }
                    }

                    Text {
                        text: root.currentTempNum + "°"
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Light
                        font.pixelSize: Math.max(32, Math.round(44 * root.s))
                        font.features: ({ "tnum": 1 })
                        topPadding: -Math.round(4 * root.s)
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: parent.width * 0.45
                    spacing: Math.max(1, Math.round(2 * root.s))

                    WeatherGlyph {
                        anchors.right: parent.right
                        code: root.wCode
                        day: root.isDay
                        iconSize: Math.max(18, Math.round(22 * root.s))
                    }

                    Text {
                        width: parent.width
                        text: root.conditionText
                        color: root.fgPrimary
                        font.family: card.tokens.fontText
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(10, Math.round(11.8 * root.s))
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: "H:" + root.highTempNum + "°  L:" + root.lowTempNum + "°"
                        color: root.fgSecondary
                        font.family: card.tokens.fontText
                        font.weight: Font.Medium
                        font.pixelSize: Math.max(9.5, Math.round(11.2 * root.s))
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }

            Rectangle {
                id: lgDiv1
                anchors.top: lgHeader.bottom
                anchors.topMargin: Math.round(6 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.dividerColor
            }

            Loader {
                id: lgHourly
                anchors.top: lgDiv1.bottom
                anchors.topMargin: Math.round(9 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(56 * root.s)
                sourceComponent: root.hourlySlice.length > 0 ? hourlyStrip : summaryPills
            }

            Rectangle {
                id: lgDiv2
                anchors.top: lgHourly.bottom
                anchors.topMargin: Math.round(8 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.dividerColor
            }

            // 5-day daily forecast list with Apple range bars
            Column {
                id: dailyCol
                anchors.top: lgDiv2.bottom
                anchors.topMargin: Math.round(8 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 0

                readonly property real rowH: Math.max(20, height / Math.max(1, root.dailySlice.length))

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

                        Text {
                            id: dLabel
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(48 * root.s)
                            text: dRow.modelData.label
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: dRow.modelData.isToday ? Font.Bold : Font.DemiBold
                            font.pixelSize: Math.max(10.5, Math.round(12.2 * root.s))
                            elide: Text.ElideRight
                        }

                        WeatherGlyph {
                            id: dIcon
                            anchors.left: dLabel.right
                            anchors.leftMargin: Math.round(4 * root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            code: dRow.modelData.wCode
                            day: true
                            iconSize: Math.max(15, Math.round(17 * root.s))
                        }

                        Text {
                            id: dLow
                            anchors.left: dIcon.right
                            anchors.leftMargin: Math.round(10 * root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(28 * root.s)
                            text: dRow.modelData.tempMin + "°"
                            color: root.fgSecondary
                            font.family: card.tokens.fontRounded
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(10, Math.round(12 * root.s))
                            font.features: ({ "tnum": 1 })
                            horizontalAlignment: Text.AlignRight
                        }

                        // Apple Weather temperature range bar
                        Item {
                            id: barTrack
                            anchors.left: dLow.right
                            anchors.leftMargin: Math.round(8 * root.s)
                            anchors.right: dHigh.left
                            anchors.rightMargin: Math.round(8 * root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            height: Math.max(4, Math.round(5 * root.s))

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

                            // Current temp white indicator dot on Today's bar
                            Rectangle {
                                visible: dRow.modelData.isToday
                                x: Math.max(0, Math.min(barTrack.width - width, barTrack.width * dRow.curFrac - width / 2))
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(6, Math.round(7.5 * root.s))
                                height: width
                                radius: width / 2
                                color: "#FFFFFF"
                                border.width: 1
                                border.color: "#4D000000"
                                antialiasing: true
                            }
                        }

                        Text {
                            id: dHigh
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(28 * root.s)
                            text: dRow.modelData.tempMax + "°"
                            color: root.fgPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Font.Bold
                            font.pixelSize: Math.max(10, Math.round(12 * root.s))
                            font.features: ({ "tnum": 1 })
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }
    }
}
