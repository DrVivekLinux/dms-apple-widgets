import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: 340
    property real defaultHeight: 170
    minWidth: 160
    minHeight: 160
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: false

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string layoutMode: root.pluginData.layout ?? "auto" // "auto" | "small" | "medium" | "large"
    readonly property bool ignoreEmptyFocus: root.pluginData.ignoreEmptyFocus ?? true
    readonly property bool showAvgLine: root.pluginData.showAvgLine ?? true
    readonly property int resetToken: root.pluginData.resetToken ?? 0
    readonly property bool isDark: appearance !== "light"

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

    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color guideColor: isDark ? "#1CFFFFFF" : "#14000000"
    readonly property color barTrack: isDark ? "#1FFFFFFF" : "#12000000"
    readonly property color hairline: isDark ? "#14FFFFFF" : "#14000000"

    readonly property string stateDir: Paths.strip(Paths.home) + "/.local/state/dms"
    readonly property string stateFilePath: stateDir + "/apple-screentime.json"

    readonly property var categoryOrder: ["productivity", "reading", "social", "entertainment", "other"]
    readonly property var categoryMeta: ({
        "productivity": { label: "Productivity", color: "#0A84FF" },
        "reading": { label: "Reading", color: "#5AC8FA" },
        "social": { label: "Social", color: "#FF9F0A" },
        "entertainment": { label: "Entertainment", color: "#FF375F" },
        "other": { label: "Other", color: "#8E8E93" }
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

    property var history: ({}) // { "YYYY-MM-DD": { total, hours: [24 maps], apps: { appId: sec } } }
    property int dataRev: 0
    property bool statsLoaded: false
    property bool statsDirty: false
    property double lastTickMs: Date.now()
    property string lastTickDate: dateKeyFor(new Date())
    property int _lastSeenResetToken: -1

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
        let maxHour = 60; // minimum 1m ceiling so early-day bars look clean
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
        // Account for hourly average reference line so it stays inside chart bounds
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
        // Clean reverse-DNS or dashed app_id suffix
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

    function ensureStateDir() {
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
            if (parsed && typeof parsed === "object") {
                root.history = pruneHistory(parsed);
            } else {
                root.history = {};
            }
        } catch (e) {
            root.history = {};
        }
        root.dataRev++;
    }

    function flushStats() {
        if (!root.statsDirty)
            return;
        ensureStateDir();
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

        // Midnight rollover check
        if (curDate !== root.lastTickDate) {
            root.lastTickDate = curDate;
            root.history = pruneHistory(root.history);
            root.dataRev++;
        }

        // Ignore huge gaps (e.g. suspend) and paused sessions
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
        ensureStateDir();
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

    // Reusable 24-hour stacked vertical bar chart
    component HourlyChart: Item {
        id: chart
        property real axisHeight: Math.max(11, Math.round(13 * root.s))
        property bool showAvg: root.showAvgLine && root.hourlyBars.hourlyAvg > 0
        readonly property real plotH: Math.max(24, height - axisHeight)
        readonly property real maxV: Math.max(60, root.hourlyBars.maxVal)
        readonly property real avgRatio: showAvg ? Math.max(0.05, Math.min(0.95, root.hourlyBars.hourlyAvg / maxV)) : 0

        // Horizontal guide lines
        Repeater {
            model: [0.0, 0.5, 1.0]

            Rectangle {
                required property real modelData
                x: 0
                y: Math.round(chart.plotH * modelData)
                width: chart.width
                height: 1
                color: root.guideColor
            }
        }

        // 24 stacked category bars
        Row {
            id: barsRow
            x: 0
            y: 0
            width: chart.width
            height: chart.plotH
            spacing: Math.max(1.5, Math.round(2.5 * root.s))

            readonly property real barW: Math.max(2, (width - spacing * 23) / 24)

            Repeater {
                model: root.hourlyBars.bars

                Item {
                    id: barCol
                    required property var modelData
                    width: barsRow.barW
                    height: chart.plotH

                    // Stacked segments from bottom up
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
                                height: Math.max(2, Math.round((modelData.sec / chart.maxV) * chart.plotH))
                                color: modelData.color
                                radius: index === 0 ? Math.min(width / 2, 2.5 * root.s) : 0
                                antialiasing: true
                            }
                        }
                    }
                }
            }
        }

        // Optional dotted 7-day average reference line
        Item {
            visible: chart.showAvg
            x: 0
            y: Math.round(chart.plotH * (1 - chart.avgRatio))
            width: chart.width
            height: 1

            Row {
                anchors.left: parent.left
                anchors.right: avgTag.left
                anchors.rightMargin: Math.round(3 * root.s)
                spacing: Math.max(2, Math.round(3 * root.s))
                clip: true

                Repeater {
                    model: Math.ceil(chart.width / Math.max(4, Math.round(6 * root.s)))

                    Rectangle {
                        width: Math.max(2, Math.round(3 * root.s))
                        height: 1
                        color: "#30D158"
                        opacity: 0.78
                    }
                }
            }

            Text {
                id: avgTag
                anchors.right: parent.right
                anchors.bottom: parent.top
                anchors.bottomMargin: 1
                text: "avg"
                color: "#30D158"
                font.family: card.tokens.fontText
                font.weight: Font.DemiBold
                font.pixelSize: Math.max(7, Math.round(8 * root.s))
            }
        }

        // Axis labels: 12a, 6a, 12p, 6p
        Item {
            x: 0
            y: chart.plotH + Math.round(2 * root.s)
            width: chart.width
            height: chart.axisHeight

            Repeater {
                model: [
                    { frac: 0.0, text: "12a" },
                    { frac: 0.25, text: "6a" },
                    { frac: 0.5, text: "12p" },
                    { frac: 0.75, text: "6p" }
                ]

                Text {
                    required property var modelData
                    x: Math.round(chart.width * modelData.frac)
                    text: modelData.text
                    color: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: Math.max(7.5, Math.round(8.5 * root.s))
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }

    // Reusable top-apps ranked list row
    component AppRankRow: Column {
        id: appRow
        property var appData: null
        property real maxSec: 1
        spacing: Math.round(3 * root.s)

        Item {
            width: appRow.width
            height: Math.max(14, Math.round(16 * root.s))

            Row {
                anchors.left: parent.left
                anchors.right: durText.left
                anchors.rightMargin: Math.round(6 * root.s)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round(5 * root.s)

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(6, Math.round(7 * root.s))
                    height: width
                    radius: width / 2
                    color: appRow.appData?.color || "#8E8E93"
                    antialiasing: true
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(24, parent.width - Math.round(12 * root.s))
                    text: appRow.appData?.name || ""
                    color: root.textPrimary
                    font.family: card.tokens.fontText
                    font.weight: Font.Medium
                    font.pixelSize: Math.max(9.5, Math.round(10.8 * root.s))
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            Text {
                id: durText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.formatDuration(appRow.appData?.sec || 0)
                color: root.textSecondary
                font.family: card.tokens.fontRounded
                font.weight: Font.DemiBold
                font.pixelSize: Math.max(9, Math.round(10.2 * root.s))
                font.features: ({ "tnum": 1 })
            }
        }

        Rectangle {
            width: appRow.width
            height: Math.max(4, Math.round(4.5 * root.s))
            radius: height / 2
            color: root.barTrack
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(height, parent.width * Math.min(1, (appRow.appData?.sec || 0) / Math.max(1, appRow.maxSec)))
                radius: height / 2
                color: appRow.appData?.color || "#8E8E93"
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
            anchors.margins: Math.round(14 * root.s)

            Column {
                id: sHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                Text {
                    text: "Screen Time"
                    color: root.textSecondary
                    font.family: card.tokens.fontText
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.max(9.5, Math.round(11 * root.s))
                }

                Text {
                    text: root.formatDuration(root.todayTotalSec)
                    color: root.textPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(20, Math.round(26 * root.s))
                    font.features: ({ "tnum": 1 })
                }
            }

            HourlyChart {
                id: sChart
                anchors.top: sHeader.bottom
                anchors.topMargin: Math.round(6 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: sFooter.top
                anchors.bottomMargin: Math.round(6 * root.s)
            }

            Column {
                id: sFooter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Math.max(1, Math.round(2 * root.s))

                Text {
                    visible: root.categoryTotals.length === 0
                    text: root.trackingActive ? "Tracking active…" : "Paused"
                    color: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: Math.max(8.5, Math.round(9.5 * root.s))
                }

                Repeater {
                    model: root.categoryTotals.slice(0, 2)

                    Item {
                        required property var modelData
                        width: sFooter.width
                        height: Math.max(12, Math.round(13.5 * root.s))

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Math.round(4 * root.s)

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(5, Math.round(6 * root.s))
                                height: width
                                radius: width / 2
                                color: modelData.color
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                color: root.textSecondary
                                font.family: card.tokens.fontText
                                font.weight: Font.Medium
                                font.pixelSize: Math.max(8.5, Math.round(9.5 * root.s))
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.formatDuration(modelData.sec)
                            color: root.textPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(8.5, Math.round(9.5 * root.s))
                            font.features: ({ "tnum": 1 })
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
            anchors.margins: Math.round(14 * root.s)

            // Left column: total + 24h stacked bars (~54%)
            Item {
                id: mLeft
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.floor((parent.width - Math.round(18 * root.s)) * 0.54)

                Column {
                    id: mHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Text {
                        text: "Screen Time"
                        color: root.textSecondary
                        font.family: card.tokens.fontText
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(9.5, Math.round(11 * root.s))
                    }

                    Text {
                        text: root.formatDuration(root.todayTotalSec)
                        color: root.textPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(22, Math.round(28 * root.s))
                        font.features: ({ "tnum": 1 })
                    }
                }

                HourlyChart {
                    anchors.top: mHeader.bottom
                    anchors.topMargin: Math.round(8 * root.s)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                }
            }

            Rectangle {
                id: mSep
                anchors.left: mLeft.right
                anchors.leftMargin: Math.round(9 * root.s)
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: root.hairline
            }

            // Right column: Top 3-4 ranked apps (~46%)
            Item {
                anchors.left: mSep.right
                anchors.leftMargin: Math.round(9 * root.s)
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom

                Text {
                    visible: root.rankedApps.length === 0
                    anchors.centerIn: parent
                    text: root.trackingActive ? "Collecting data…" : "Paused"
                    color: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: Math.max(9.5, Math.round(11 * root.s))
                }

                Column {
                    id: mAppsCol
                    visible: root.rankedApps.length > 0
                    anchors.fill: parent
                    spacing: Math.round(9 * root.s)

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
            anchors.margins: Math.round(16 * root.s)

            // Top header with 7-day average delta
            Item {
                id: lHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(44 * root.s)

                Column {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Text {
                        text: "Screen Time"
                        color: root.textSecondary
                        font.family: card.tokens.fontText
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
                    }

                    Text {
                        text: root.formatDuration(root.todayTotalSec)
                        color: root.textPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(24, Math.round(30 * root.s))
                        font.features: ({ "tnum": 1 })
                    }
                }

                Text {
                    visible: root.dailyAvgSec > 60
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(4 * root.s)
                    text: (root.avgDeltaPct <= 0 ? "↓ " : "↑ ") + Math.abs(root.avgDeltaPct) + "% from avg"
                    color: root.avgDeltaPct <= 0 ? card.tokens.green : card.tokens.orange
                    font.family: card.tokens.fontText
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.max(9.5, Math.round(11 * root.s))
                    font.features: ({ "tnum": 1 })
                }
            }

            // Full-width 24-hour stacked bar chart
            HourlyChart {
                id: lChart
                anchors.top: lHeader.bottom
                anchors.topMargin: Math.round(8 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(84 * root.s)
            }

            // Middle strip: Top 3 category columns
            Row {
                id: catStrip
                anchors.top: lChart.bottom
                anchors.topMargin: Math.round(8 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.round(32 * root.s)

                readonly property var top3: root.categoryTotals.slice(0, 3)
                readonly property real colW: width / Math.max(1, top3.length)

                Repeater {
                    model: catStrip.top3

                    Column {
                        required property var modelData
                        width: catStrip.colW
                        spacing: 1

                        Text {
                            width: parent.width
                            text: modelData.label
                            color: modelData.color
                            font.family: card.tokens.fontText
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.formatDuration(modelData.sec)
                            color: root.textPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Font.Bold
                            font.pixelSize: Math.max(11, Math.round(13 * root.s))
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }

            Rectangle {
                id: lDiv
                anchors.top: catStrip.bottom
                anchors.topMargin: Math.round(6 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: root.hairline
            }

            // Bottom section: Top 5-6 ranked apps
            Column {
                id: lAppsCol
                anchors.top: lDiv.bottom
                anchors.topMargin: Math.round(8 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Math.round(6 * root.s)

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
