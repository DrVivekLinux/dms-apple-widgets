import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: Math.round(Theme.spacingXL * 14.2)
    property real defaultHeight: Math.round(Theme.spacingXL * 7.1)
    minWidth: Math.round(Theme.spacingXL * 6.7)
    minHeight: Math.round(Theme.spacingXL * 6.7)
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: false

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string layoutMode: root.pluginData.layout ?? "auto" // "auto" | "small" | "medium" | "large"
    readonly property bool ignoreEmptyFocus: root.pluginData.ignoreEmptyFocus ?? true
    readonly property bool showAvgLine: root.pluginData.showAvgLine ?? true
    readonly property int resetToken: root.pluginData.resetToken ?? 0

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

    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color guideColor: card.tokens.subtleFill(appearance, 0.11)
    readonly property color barTrack: card.tokens.subtleFill(appearance, 0.12)
    readonly property color hairline: card.tokens.innerHairline(appearance)

    readonly property string stateDir: Paths.strip(Paths.home) + "/.local/state/dms"
    readonly property string stateFilePath: stateDir + "/apple-screentime.json"

    readonly property var categoryOrder: ["productivity", "reading", "social", "entertainment", "other"]
    readonly property var categoryMeta: ({
        "productivity": { label: "Productivity", color: Theme.info },
        "reading": { label: "Reading", color: Theme.secondary },
        "social": { label: "Social", color: Theme.warning },
        "entertainment": { label: "Entertainment", color: Theme.tertiary },
        "other": { label: "Other", color: Theme.outline }
    })

    // Compositor-agnostic focused window detection (Wayland ToplevelManager primary, Niri fallback)
    readonly property string activeAppId: {
        const top = ToplevelManager.activeToplevel;
        if (top && top.appId) {
            const id = String(top.appId).trim();
            if (id !== "")
                return id;
        }
        if (CompositorService.isNiri) {
            const wins = NiriService.windows || [];
            for (let i = 0; i < wins.length; i++) {
                if (wins[i] && wins[i].is_focused)
                    return String(wins[i].app_id || "").trim();
            }
        }
        return "";
    }

    readonly property bool sessionAway: SessionService.locked || SessionService.sleepRequested || SessionService.idleHint
    readonly property bool trackingActive: !sessionAway && (activeAppId !== "" || !ignoreEmptyFocus)

    property var history: ({})
    property int dataRev: 0
    property bool statsLoaded: false
    property bool statsDirty: false
    property double lastTickMs: Date.now()
    property string lastTickDate: dateKeyFor(new Date())
    property int _lastSeenResetToken: -1
    property bool _stateDirEnsured: false

    readonly property string todayKey: {
        void dataRev;
        return dateKeyFor(new Date());
    }

    readonly property var todayBucket: {
        void dataRev;
        const existing = history[todayKey];
        if (existing)
            return existing;
        return emptyDay();
    }

    readonly property int todayTotalSec: {
        void dataRev;
        return Math.round(todayBucket.total || 0);
    }

    readonly property real dailyAvgSec: {
        void dataRev;
        const keys = Object.keys(history).sort();
        const prior = keys.filter(k => k !== todayKey && (history[k]?.total || 0) > 0);
        if (prior.length === 0)
            return 0;
        let sum = 0;
        for (let i = 0; i < prior.length; i++)
            sum += history[prior[i]].total || 0;
        return sum / prior.length;
    }

    readonly property int avgDeltaPct: {
        if (dailyAvgSec <= 60)
            return 0;
        return Math.round(((todayTotalSec - dailyAvgSec) / dailyAvgSec) * 100);
    }

    readonly property var hourlyBars: {
        void dataRev;
        const hrs = todayBucket.hours || [];
        let maxHour = 60;
        const out = [];
        for (let h = 0; h < 24; h++) {
            const bucket = hrs[h] || {};
            let total = 0;
            const segs = [];
            for (let c = categoryOrder.length - 1; c >= 0; c--) {
                const ck = categoryOrder[c];
                const v = bucket[ck] || 0;
                if (v > 0) {
                    total += v;
                    segs.push({ cat: ck, color: categoryMeta[ck].color, sec: v });
                }
            }
            if (total > maxHour)
                maxHour = total;
            out.push({ hour: h, total: total, segments: segs });
        }
        const hourlyAvg = dailyAvgSec > 0 ? Math.min(3600, dailyAvgSec / 12) : 0;
        if (showAvgLine && hourlyAvg > maxHour)
            maxHour = hourlyAvg * 1.1;
        return { bars: out, maxVal: maxHour, hourlyAvg: hourlyAvg };
    }

    readonly property var categoryTotals: {
        void dataRev;
        const hrs = todayBucket.hours || [];
        const sums = {};
        for (let h = 0; h < 24; h++) {
            const b = hrs[h] || {};
            for (const ck in b)
                sums[ck] = (sums[ck] || 0) + (b[ck] || 0);
        }
        const arr = [];
        for (let c = 0; c < categoryOrder.length; c++) {
            const ck = categoryOrder[c];
            const sec = Math.round(sums[ck] || 0);
            if (sec > 0) {
                arr.push({
                    key: ck,
                    label: categoryMeta[ck].label,
                    color: categoryMeta[ck].color,
                    sec: sec
                });
            }
        }
        arr.sort((a, b) => b.sec - a.sec);
        return arr;
    }

    readonly property var rankedApps: {
        void dataRev;
        const map = todayBucket.apps || {};
        const arr = [];
        for (const id in map) {
            const sec = Math.round(map[id] || 0);
            if (sec <= 0)
                continue;
            const catKey = categorizeApp(id);
            arr.push({
                id: id,
                name: friendlyAppName(id),
                category: catKey,
                color: categoryMeta[catKey].color,
                sec: sec
            });
        }
        arr.sort((a, b) => b.sec - a.sec);
        return arr;
    }

    function dateKeyFor(d) {
        const pad = n => n < 10 ? "0" + n : String(n);
        return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
    }

    function emptyDay() {
        const hrs = [];
        for (let i = 0; i < 24; i++)
            hrs.push({});
        return { total: 0, hours: hrs, apps: {} };
    }

    function categorizeApp(rawId) {
        const s = String(rawId || "").toLowerCase();
        if (!s)
            return "other";
        const prod = ["obsidian", "code", "zed", "kitty", "alacritty", "ghostty", "libreoffice", "okular", "evince", "anki", "zathura"];
        const read = ["firefox", "zen", "chromium", "brave", "google-chrome", "vivaldi"];
        const social = ["discord", "vesktop", "org.telegram.desktop", "telegram", "signal", "slack", "element"];
        const ent = ["mpv", "vlc", "spotify", "steam", "lutris", "freetube"];
        for (let i = 0; i < prod.length; i++)
            if (s.includes(prod[i]))
                return "productivity";
        for (let i = 0; i < read.length; i++)
            if (s.includes(read[i]))
                return "reading";
        for (let i = 0; i < social.length; i++)
            if (s.includes(social[i]))
                return "social";
        for (let i = 0; i < ent.length; i++)
            if (s.includes(ent[i]))
                return "entertainment";
        return "other";
    }

    function friendlyAppName(rawId) {
        const s = String(rawId || "").trim();
        const low = s.toLowerCase();
        if (!low)
            return "Desktop";
        const known = {
            "obsidian": "Obsidian",
            "code": "VS Code",
            "zed": "Zed",
            "kitty": "Kitty",
            "alacritty": "Alacritty",
            "ghostty": "Ghostty",
            "libreoffice": "LibreOffice",
            "okular": "Okular",
            "evince": "Evince",
            "anki": "Anki",
            "zathura": "Zathura",
            "firefox": "Firefox",
            "zen": "Zen Browser",
            "chromium": "Chromium",
            "brave": "Brave",
            "google-chrome": "Chrome",
            "vivaldi": "Vivaldi",
            "discord": "Discord",
            "vesktop": "Vesktop",
            "org.telegram.desktop": "Telegram",
            "telegram": "Telegram",
            "signal": "Signal",
            "slack": "Slack",
            "element": "Element",
            "mpv": "mpv",
            "vlc": "VLC",
            "spotify": "Spotify",
            "steam": "Steam",
            "lutris": "Lutris",
            "freetube": "FreeTube"
        };
        if (known[low])
            return known[low];
        for (const k in known) {
            if (low.includes(k))
                return known[k];
        }
        const lastDot = s.lastIndexOf(".");
        const base = (lastDot >= 0 && lastDot < s.length - 1) ? s.substring(lastDot + 1) : s;
        return base.replace(/[-_]+/g, " ").replace(/\b\w/g, ch => ch.toUpperCase());
    }

    function formatDuration(sec) {
        const total = Math.max(0, Math.round(sec || 0));
        if (total < 60)
            return total > 0 ? "<1m" : "0m";
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        if (h > 0)
            return m > 0 ? (h + "h " + m + "m") : (h + "h");
        return m + "m";
    }

    function pruneHistory(hist) {
        const keys = Object.keys(hist).sort();
        if (keys.length <= 7)
            return hist;
        const keep = keys.slice(keys.length - 7);
        const out = {};
        for (let i = 0; i < keep.length; i++)
            out[keep[i]] = hist[keep[i]];
        return out;
    }

    function ensureStateDirOnce() {
        if (root._stateDirEnsured)
            return;
        root._stateDirEnsured = true;
        Quickshell.execDetached(["mkdir", "-p", root.stateDir]);
    }

    function loadStats(raw) {
        if (root.statsLoaded)
            return;
        root.statsLoaded = true;
        try {
            if (!raw || !raw.trim()) {
                root.history = {};
                return;
            }
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object")
                root.history = pruneHistory(parsed);
            else
                root.history = {};
        } catch (e) {
            root.history = {};
        }
        root.dataRev++;
    }

    function flushStats() {
        if (!root.statsDirty)
            return;
        root.statsDirty = false;
        const payload = JSON.stringify(pruneHistory(root.history), null, 2);
        stateFile.setText(payload);
    }

    function recordTick() {
        const now = new Date();
        const nowMs = now.getTime();
        const curDate = dateKeyFor(now);
        const rawElapsed = Math.round((nowMs - root.lastTickMs) / 1000);
        root.lastTickMs = nowMs;

        if (curDate !== root.lastTickDate) {
            root.lastTickDate = curDate;
            root.history = pruneHistory(root.history);
            root.dataRev++;
        }

        if (!root.trackingActive || rawElapsed <= 0 || rawElapsed > 45)
            return;

        const elapsed = rawElapsed;
        const hour = now.getHours();
        const appId = (root.activeAppId || "desktop").toLowerCase();
        const catKey = categorizeApp(appId);

        let day = root.history[curDate];
        if (!day || !day.hours || day.hours.length !== 24) {
            day = emptyDay();
            root.history[curDate] = day;
        }
        day.total = (day.total || 0) + elapsed;
        day.hours[hour][catKey] = (day.hours[hour][catKey] || 0) + elapsed;
        day.apps[appId] = (day.apps[appId] || 0) + elapsed;

        root.statsDirty = true;
        root.dataRev++;
    }

    function clearToday() {
        const curDate = dateKeyFor(new Date());
        const copy = Object.assign({}, root.history);
        copy[curDate] = emptyDay();
        root.history = copy;
        root.statsDirty = true;
        root.dataRev++;
        root.flushStats();
    }

    onResetTokenChanged: {
        if (_lastSeenResetToken === -1) {
            _lastSeenResetToken = resetToken;
            return;
        }
        if (resetToken !== _lastSeenResetToken) {
            _lastSeenResetToken = resetToken;
            clearToday();
        }
    }

    Component.onCompleted: {
        _lastSeenResetToken = resetToken;
        ensureStateDirOnce();
        lastTickMs = Date.now();
        lastTickDate = dateKeyFor(new Date());
    }

    Component.onDestruction: {
        flushStats();
    }

    Connections {
        target: SessionService

        function onSessionLocked() {
            root.flushStats();
        }

        function onSessionResumed() {
            root.lastTickMs = Date.now();
            root.lastTickDate = root.dateKeyFor(new Date());
            root.dataRev++;
        }
    }

    FileView {
        id: stateFile
        path: root.stateFilePath
        watchChanges: false
        atomicWrites: true
        printErrors: false
        onLoaded: root.loadStats(text())
        onLoadFailed: {
            root.statsLoaded = true;
            root.history = {};
        }
    }

    Timer {
        id: tickTimer
        interval: 10000
        repeat: true
        running: true
        onTriggered: root.recordTick()
    }

    Timer {
        id: flushTimer
        interval: 60000
        repeat: true
        running: true
        onTriggered: root.flushStats()
    }

    component HourlyChart: Item {
        id: chart
        property real axisHeight: Math.max(Theme.fontSizeXSmall, Math.round(Theme.spacingM * 1.08 * root.s))
        property bool showAvg: root.showAvgLine && root.hourlyBars.hourlyAvg > 0
        readonly property real plotH: Math.max(Theme.spacingXL, height - axisHeight)
        readonly property real maxV: Math.max(60, root.hourlyBars.maxVal)
        readonly property real avgRatio: showAvg ? Math.max(0.05, Math.min(0.95, root.hourlyBars.hourlyAvg / maxV)) : 0

        Repeater {
            model: [0.0, 0.5, 1.0]

            Rectangle {
                required property real modelData
                x: 0
                y: Math.round(chart.plotH * modelData)
                width: chart.width
                height: Theme.dividerWidth
                color: root.guideColor
            }
        }

        Row {
            id: barsRow
            x: 0
            y: 0
            width: chart.width
            height: chart.plotH
            spacing: Math.max(Theme.spacingXXS * 0.75, Math.round(Theme.spacingXXS * 1.25 * root.s))

            readonly property real barW: Math.max(Theme.spacingXXS, (width - spacing * 23) / 24)

            Repeater {
                model: root.hourlyBars.bars

                Item {
                    id: barCol
                    required property var modelData
                    width: barsRow.barW
                    height: chart.plotH

                    Column {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: barCol.modelData.segments

                            Rectangle {
                                required property int index
                                required property var modelData
                                width: barCol.width
                                height: Math.max(Theme.spacingXXS, Math.round((modelData.sec / chart.maxV) * chart.plotH))
                                color: modelData.color
                                radius: index === 0 ? Math.min(width / 2, Theme.spacingXXS * 1.25 * root.s) : 0
                                antialiasing: true
                            }
                        }
                    }
                }
            }
        }

        Item {
            visible: chart.showAvg
            x: 0
            y: Math.round(chart.plotH * (1 - chart.avgRatio))
            width: chart.width
            height: Theme.dividerWidth

            Row {
                anchors.left: parent.left
                anchors.right: avgTag.left
                anchors.rightMargin: card.tokens.space(Theme.spacingXS * 0.75, root.s)
                spacing: Math.max(Theme.spacingXXS, card.tokens.space(Theme.spacingXS * 0.75, root.s))
                clip: true

                Repeater {
                    model: Math.ceil(chart.width / Math.max(Theme.spacingXS, card.tokens.space(Theme.spacingS * 0.75, root.s)))

                    Rectangle {
                        width: Math.max(Theme.spacingXXS, card.tokens.space(Theme.spacingXS * 0.75, root.s))
                        height: Theme.dividerWidth
                        color: card.tokens.green
                        opacity: 0.78
                    }
                }
            }

            StyledText {
                id: avgTag
                anchors.right: parent.right
                anchors.bottom: parent.top
                anchors.bottomMargin: 1
                text: "avg"
                color: card.tokens.green
                font.family: card.tokens.fontText
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.8)
                wrapMode: Text.NoWrap
            }
        }

        Item {
            x: 0
            y: chart.plotH + Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))
            width: chart.width
            height: chart.axisHeight

            Repeater {
                model: [
                    { frac: 0.0, text: "12a" },
                    { frac: 0.25, text: "6a" },
                    { frac: 0.5, text: "12p" },
                    { frac: 0.75, text: "6p" }
                ]

                StyledText {
                    required property var modelData
                    x: Math.round(chart.width * modelData.frac)
                    text: modelData.text
                    color: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.85)
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.NoWrap
                }
            }
        }
    }

    component AppRankRow: Column {
        id: appRow
        property var appData: null
        property real maxSec: 1
        spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

        Item {
            width: appRow.width
            height: Math.max(Theme.fontSizeSmall, Math.round(Theme.iconSizeSmall * root.s))

            Row {
                anchors.left: parent.left
                anchors.right: durText.left
                anchors.rightMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                anchors.verticalCenter: parent.verticalCenter
                spacing: card.tokens.space(Theme.spacingXS * 1.25, root.s)

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Theme.spacingS * 0.75, Math.round(Theme.spacingS * 0.88 * root.s))
                    height: width
                    radius: width / 2
                    color: appRow.appData?.color || Theme.outline
                    antialiasing: true
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Theme.spacingXL, parent.width - card.tokens.space(Theme.spacingM, root.s))
                    text: appRow.appData?.name || ""
                    color: root.textPrimary
                    font.family: card.tokens.fontText
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.08)
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            StyledText {
                id: durText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.formatDuration(appRow.appData?.sec || 0)
                color: root.textSecondary
                font.family: card.tokens.fontRounded
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.02)
                font.features: ({ "tnum": 1 })
                wrapMode: Text.NoWrap
            }
        }

        Rectangle {
            width: appRow.width
            height: Math.max(Theme.spacingXS, Math.round(Theme.spacingXS * 1.12 * root.s))
            radius: height / 2
            color: root.barTrack
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(height, parent.width * Math.min(1, (appRow.appData?.sec || 0) / Math.max(1, appRow.maxSec)))
                radius: height / 2
                color: appRow.appData?.color || Theme.outline
                antialiasing: true
            }
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

        Loader {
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

    // Layout 1: Small (1x1)
    Component {
        id: smallLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingM * 1.15, root.s)

            Column {
                id: sHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                StyledText {
                    text: "Screen Time"
                    color: root.textSecondary
                    font.family: card.tokens.fontText
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.1)
                    wrapMode: Text.NoWrap
                }

                StyledText {
                    text: root.formatDuration(root.todayTotalSec)
                    color: root.textPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightBold
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXXLarge, root.s, 0.93)
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.NoWrap
                }
            }

            HourlyChart {
                anchors.top: sHeader.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: sFooter.top
                anchors.bottomMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
            }

            Column {
                id: sFooter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                StyledText {
                    visible: root.categoryTotals.length === 0
                    text: root.trackingActive ? "Tracking active…" : "Paused"
                    color: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.95)
                    wrapMode: Text.NoWrap
                }

                Repeater {
                    model: root.categoryTotals.slice(0, 2)

                    Item {
                        required property var modelData
                        width: sFooter.width
                        height: Math.max(Theme.fontSizeSmall, Math.round(Theme.fontSizeMedium * root.s))

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: card.tokens.space(Theme.spacingXS, root.s)

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(Theme.spacingXS * 1.25, Math.round(Theme.spacingS * 0.75 * root.s))
                                height: width
                                radius: width / 2
                                color: modelData.color
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                color: root.textSecondary
                                font.family: card.tokens.fontText
                                font.weight: Theme.fontWeightMedium
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.95)
                                wrapMode: Text.NoWrap
                            }
                        }

                        StyledText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.formatDuration(modelData.sec)
                            color: root.textPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.95)
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.NoWrap
                        }
                    }
                }
            }
        }
    }

    // Layout 2: Medium (2x1)
    Component {
        id: mediumLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingM * 1.15, root.s)

            Item {
                id: mLeft
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.floor((parent.width - card.tokens.space(Theme.spacingL + Theme.spacingXXS, root.s)) * 0.54)

                Column {
                    id: mHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    StyledText {
                        text: "Screen Time"
                        color: root.textSecondary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.1)
                        wrapMode: Text.NoWrap
                    }

                    StyledText {
                        text: root.formatDuration(root.todayTotalSec)
                        color: root.textPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXXLarge, root.s, 1.0)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                    }
                }

                HourlyChart {
                    anchors.top: mHeader.bottom
                    anchors.topMargin: card.tokens.space(Theme.spacingS, root.s)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                }
            }

            Rectangle {
                id: mSep
                anchors.left: mLeft.right
                anchors.leftMargin: card.tokens.space(Theme.spacingS * 1.12, root.s)
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(1, Math.round(Theme.spacingXXS / 2))
                color: root.hairline
            }

            Item {
                anchors.left: mSep.right
                anchors.leftMargin: card.tokens.space(Theme.spacingS * 1.12, root.s)
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom

                StyledText {
                    visible: root.rankedApps.length === 0
                    anchors.centerIn: parent
                    text: root.trackingActive ? "Collecting data…" : "Paused"
                    color: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.1)
                    wrapMode: Text.NoWrap
                }

                Column {
                    id: mAppsCol
                    visible: root.rankedApps.length > 0
                    anchors.fill: parent
                    spacing: card.tokens.space(Theme.spacingS * 1.12, root.s)

                    readonly property real maxSec: root.rankedApps.length > 0 ? root.rankedApps[0].sec : 1

                    Repeater {
                        model: root.rankedApps.slice(0, 4)

                        AppRankRow {
                            required property var modelData
                            width: mAppsCol.width
                            appData: modelData
                            maxSec: mAppsCol.maxSec
                        }
                    }
                }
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
                id: lHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(Theme.spacingXL * 1.84 * root.s)

                Column {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    StyledText {
                        text: "Screen Time"
                        color: root.textSecondary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.96)
                        wrapMode: Text.NoWrap
                    }

                    StyledText {
                        text: root.formatDuration(root.todayTotalSec)
                        color: root.textPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXXLarge, root.s, 1.07)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                    }
                }

                StyledText {
                    visible: root.dailyAvgSec > 60
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: card.tokens.space(Theme.spacingXS, root.s)
                    text: (root.avgDeltaPct <= 0 ? "↓ " : "↑ ") + Math.abs(root.avgDeltaPct) + "% from avg"
                    color: root.avgDeltaPct <= 0 ? card.tokens.green : card.tokens.orange
                    font.family: card.tokens.fontText
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.1)
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.NoWrap
                }
            }

            HourlyChart {
                id: lChart
                anchors.top: lHeader.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(Theme.spacingXL * 3.5 * root.s)
            }

            Row {
                id: catStrip
                anchors.top: lChart.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(Theme.spacingXL * 1.33 * root.s)

                readonly property var top3: root.categoryTotals.slice(0, 3)
                readonly property real colW: width / Math.max(1, top3.length)

                Repeater {
                    model: catStrip.top3

                    Column {
                        required property var modelData
                        width: catStrip.colW
                        spacing: 1

                        StyledText {
                            width: parent.width
                            text: modelData.label
                            color: modelData.color
                            font.family: card.tokens.fontText
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        StyledText {
                            width: parent.width
                            text: root.formatDuration(modelData.sec)
                            color: root.textPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Theme.fontWeightBold
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.08)
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.NoWrap
                        }
                    }
                }
            }

            Rectangle {
                id: lDiv
                anchors.top: catStrip.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(1, Math.round(Theme.spacingXXS / 2))
                color: root.hairline
            }

            Column {
                id: lAppsCol
                anchors.top: lDiv.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                readonly property real maxSec: root.rankedApps.length > 0 ? root.rankedApps[0].sec : 1

                Repeater {
                    model: root.rankedApps.slice(0, 5)

                    AppRankRow {
                        required property var modelData
                        width: lAppsCol.width
                        appData: modelData
                        maxSec: lAppsCol.maxSec
                    }
                }
            }
        }
    }
}
