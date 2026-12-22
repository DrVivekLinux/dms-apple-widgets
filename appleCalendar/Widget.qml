import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: Math.round(Theme.spacingXL * 7.5)
    property real defaultHeight: Math.round(Theme.spacingXL * 7.5)
    minWidth: Math.round(Theme.spacingXL * 5.8)
    minHeight: Math.round(Theme.spacingXL * 5.8)
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: false

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string layout: root.pluginData.layout ?? "month" // "month" | "date" | "split"
    readonly property bool weekStartMonday: root.pluginData.weekStartMonday ?? false
    readonly property string effectiveLayout: (layout === "split" || width >= height * 1.55) ? "split" : layout

    readonly property real s: effectiveLayout === "split"
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((effectiveLayout === "split" ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)

    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color weekendText: Theme.withAlpha(textPrimary, 0.45)
    readonly property color accentRed: card.tokens.red
    readonly property color dividerColor: card.tokens.innerHairline(appearance)

    property date now: clock.date ?? new Date()
    readonly property int currentYear: now.getFullYear()
    readonly property int currentMonth: now.getMonth()
    readonly property int currentDay: now.getDate()
    readonly property string todayKey: formatDateKey(currentYear, currentMonth, currentDay)

    property var localEvents: []
    readonly property var events: {
        const merged = [];
        const seen = {};
        const byDate = CalendarService.eventsByDate || {};

        for (const dateKey in byDate) {
            const list = byDate[dateKey] || [];
            for (let i = 0; i < list.length; i++) {
                const ev = list[i];
                if (!ev || !ev.title)
                    continue;
                let timeStr = "";
                if (!ev.allDay && ev.start) {
                    const sd = (ev.start instanceof Date) ? ev.start : new Date(ev.start);
                    if (!isNaN(sd.getTime()))
                        timeStr = pad2(sd.getHours()) + ":" + pad2(sd.getMinutes());
                }
                const title = String(ev.title);
                const sig = dateKey + "|" + timeStr + "|" + title;
                if (seen[sig])
                    continue;
                seen[sig] = true;
                merged.push({
                    date: dateKey,
                    time: timeStr,
                    title: title,
                    color: ev.color || card.tokens.blue
                });
            }
        }

        for (let i = 0; i < localEvents.length; i++) {
            const ev = localEvents[i];
            if (!ev || !ev.date || !ev.title)
                continue;
            const timeStr = (ev.time || "").trim();
            const title = String(ev.title);
            const sig = ev.date + "|" + timeStr + "|" + title;
            if (seen[sig])
                continue;
            seen[sig] = true;
            merged.push({
                date: String(ev.date),
                time: timeStr,
                title: title,
                color: ev.color || card.tokens.blue
            });
        }

        return merged;
    }

    function requestCalendarRange() {
        const start = new Date(currentYear, currentMonth, 1);
        const end = new Date(currentYear, currentMonth + 2, 0);
        CalendarService.loadEvents(start, end);
    }

    Component.onCompleted: requestCalendarRange()
    onCurrentMonthChanged: requestCalendarRange()
    onCurrentYearChanged: requestCalendarRange()
    readonly property var todayEvents: filterEventsForDate(todayKey)
    readonly property var nextTodayEvent: {
        const nowTime = pad2(now.getHours()) + ":" + pad2(now.getMinutes());
        for (let i = 0; i < todayEvents.length; i++) {
            const ev = todayEvents[i];
            const t = (ev.time || "").trim();
            if (!t || t >= nowTime)
                return ev;
        }
        return null;
    }
    readonly property var upcomingEvents: {
        const out = [];
        for (let i = 0; i < events.length; i++) {
            const ev = events[i];
            if (!ev || !ev.date || !ev.title)
                continue;
            if (ev.date >= todayKey)
                out.push(ev);
        }
        out.sort((a, b) => {
            if (a.date !== b.date)
                return a.date < b.date ? -1 : 1;
            const ta = (a.time || "99:99");
            const tb = (b.time || "99:99");
            return ta < tb ? -1 : (ta > tb ? 1 : 0);
        });
        return out.slice(0, 5);
    }

    readonly property var eventDatesMap: {
        const map = {};
        for (let i = 0; i < events.length; i++) {
            const ev = events[i];
            if (ev && ev.date)
                map[ev.date] = true;
        }
        return map;
    }

    readonly property var weekdayLabels: weekStartMonday
        ? ["M", "T", "W", "T", "F", "S", "S"]
        : ["S", "M", "T", "W", "T", "F", "S"]

    readonly property var calendarCells: {
        const firstDay = new Date(currentYear, currentMonth, 1).getDay();
        const offset = weekStartMonday ? (firstDay + 6) % 7 : firstDay;
        const daysInMonth = new Date(currentYear, currentMonth + 1, 0).getDate();
        const cells = [];
        for (let i = 0; i < 42; i++) {
            const dayNum = i - offset + 1;
            const col = i % 7;
            const isWeekend = weekStartMonday ? (col === 5 || col === 6) : (col === 0 || col === 6);
            if (dayNum >= 1 && dayNum <= daysInMonth) {
                const key = formatDateKey(currentYear, currentMonth, dayNum);
                cells.push({
                    day: dayNum,
                    inMonth: true,
                    isToday: dayNum === currentDay,
                    isWeekend: isWeekend,
                    hasEvent: !!eventDatesMap[key]
                });
            } else {
                cells.push({
                    day: 0,
                    inMonth: false,
                    isToday: false,
                    isWeekend: isWeekend,
                    hasEvent: false
                });
            }
        }
        return cells;
    }

    function pad2(n) {
        return n < 10 ? "0" + n : String(n);
    }

    function formatDateKey(y, m, d) {
        return y + "-" + pad2(m + 1) + "-" + pad2(d);
    }

    function filterEventsForDate(dateKey) {
        const list = [];
        for (let i = 0; i < events.length; i++) {
            const ev = events[i];
            if (ev && ev.date === dateKey && ev.title)
                list.push(ev);
        }
        list.sort((a, b) => {
            const ta = (a.time || "99:99");
            const tb = (b.time || "99:99");
            return ta < tb ? -1 : (ta > tb ? 1 : 0);
        });
        return list;
    }

    function formatEventDateLabel(dateKey) {
        if (dateKey === todayKey)
            return "TODAY";
        const parts = dateKey.split("-");
        if (parts.length !== 3)
            return dateKey;
        const d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10));
        return d.toLocaleDateString(Qt.locale(), "ddd, MMM d").toUpperCase();
    }

    function parseEvents(raw) {
        try {
            if (!raw || !raw.trim()) {
                root.localEvents = [];
                return;
            }
            const parsed = JSON.parse(raw);
            root.localEvents = Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            root.localEvents = [];
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        onDateChanged: root.now = clock.date ?? new Date()
    }

    Connections {
        target: SessionService

        function onSessionResumed() {
            clock.enabled = false;
            clock.enabled = true;
            root.now = new Date();
        }
    }

    FileView {
        id: eventsFile
        path: Paths.strip(Paths.config) + "/apple-calendar-events.json"
        watchChanges: true
        printErrors: false
        onLoaded: root.parseEvents(text())
        onLoadFailed: root.localEvents = []
        onFileChanged: reload()
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

        Loader {
            anchors.fill: parent
            sourceComponent: root.effectiveLayout === "date"
                ? dateLayout
                : (root.effectiveLayout === "split" ? splitLayout : monthLayout)
        }
    }

    // Reusable compact month grid component
    Component {
        id: monthGridCore

        Column {
            id: gridCol
            property real unit: root.s
            spacing: Math.max(Theme.spacingXXS, card.tokens.space(Theme.spacingXS, unit))

            StyledText {
                width: parent.width
                text: root.now.toLocaleDateString(Qt.locale(), "MMMM").toUpperCase()
                color: root.accentRed
                font.family: card.tokens.fontDisplay
                font.weight: Theme.fontWeightBold
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, gridCol.unit, 0.96)
                font.letterSpacing: Math.max(Theme.spacingXXS * 0.1, Theme.spacingXXS * 0.22 * gridCol.unit)
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }

            Row {
                width: parent.width

                Repeater {
                    model: root.weekdayLabels

                    StyledText {
                        required property int index
                        required property string modelData
                        readonly property bool isWeekend: root.weekStartMonday
                            ? (index === 5 || index === 6)
                            : (index === 0 || index === 6)

                        width: gridCol.width / 7
                        height: Math.max(Theme.fontSizeXSmall, Math.round(Theme.fontSizeSmall * 1.08 * gridCol.unit))
                        text: modelData
                        color: isWeekend ? root.weekendText : root.textPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, gridCol.unit, 0.92)
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Grid {
                id: daysGrid
                width: parent.width
                columns: 7
                readonly property real cellW: width / 7
                readonly property real titleH: Math.max(Theme.fontSizeXSmall, Math.round(Theme.fontSizeSmall * gridCol.unit))
                readonly property real headH: Math.max(Theme.fontSizeXSmall, Math.round(Theme.fontSizeSmall * 1.08 * gridCol.unit))
                readonly property real availH: Math.max(Theme.spacingXL * 2.5, gridCol.height - (titleH + headH + gridCol.spacing * 2 + Theme.spacingXS * gridCol.unit))
                readonly property real cellH: Math.min(cellW * 1.05, availH / 6)

                Repeater {
                    model: root.calendarCells

                    Item {
                        id: dayCell
                        required property var modelData
                        width: daysGrid.cellW
                        height: daysGrid.cellH

                        readonly property real badgeSize: Math.max(Theme.fontSizeSmall, Math.min(width, height) * 0.96)

                        Rectangle {
                            visible: dayCell.modelData.isToday
                            anchors.centerIn: parent
                            width: dayCell.badgeSize
                            height: dayCell.badgeSize
                            radius: width / 2
                            color: root.accentRed
                            antialiasing: true
                        }

                        StyledText {
                            visible: dayCell.modelData.inMonth
                            anchors.centerIn: parent
                            text: dayCell.modelData.day > 0 ? dayCell.modelData.day.toString() : ""
                            color: dayCell.modelData.isToday
                                ? card.tokens.onOverlayText(1.0)
                                : (dayCell.modelData.isWeekend ? root.weekendText : root.textPrimary)
                            font.family: card.tokens.fontRounded
                            font.weight: dayCell.modelData.isToday ? Theme.fontWeightBold : Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, gridCol.unit, 0.96)
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.NoWrap
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        Rectangle {
                            visible: dayCell.modelData.inMonth && !dayCell.modelData.isToday && dayCell.modelData.hasEvent
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Math.max(Theme.dividerWidth * 0.5, Theme.spacingXXS * 0.4 * gridCol.unit)
                            width: Math.max(Theme.spacingXXS, Theme.spacingXXS * 1.25 * gridCol.unit)
                            height: width
                            radius: width / 2
                            color: root.accentRed
                            antialiasing: true
                        }
                    }
                }
            }
        }
    }

    // Layout 1: Small Month Grid
    Component {
        id: monthLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingM, root.s)

            Loader {
                anchors.fill: parent
                sourceComponent: monthGridCore
                onLoaded: {
                    if (item)
                        item.unit = Qt.binding(() => root.s);
                }
            }
        }
    }

    // Layout 2: Small Today Date Card
    Component {
        id: dateLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingL, root.s)

            Column {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                StyledText {
                    width: parent.width
                    text: root.now.toLocaleDateString(Qt.locale(), "dddd").toUpperCase()
                    color: root.accentRed
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightBold
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.04)
                    font.letterSpacing: Math.max(Theme.spacingXXS * 0.15, Theme.spacingXXS * 0.3 * root.s)
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }

                StyledText {
                    width: parent.width
                    text: root.currentDay.toString()
                    color: root.textPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Light
                    font.pixelSize: Math.max(Theme.fontSizeXXLarge * 1.5, Math.round(Theme.fontSizeXXLarge * 2.4 * root.s))
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.NoWrap
                    topPadding: -card.tokens.space(Theme.spacingXS, root.s)
                }
            }

            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                Rectangle {
                    visible: root.nextTodayEvent !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Theme.spacingXXS, Theme.spacingXS * 0.75 * root.s)
                    height: Math.max(Theme.spacingM, Theme.spacingL * 1.1 * root.s)
                    radius: width / 2
                    color: root.nextTodayEvent?.color || card.tokens.blue
                    antialiasing: true
                }

                StyledText {
                    width: parent.width - (root.nextTodayEvent !== null ? card.tokens.space(Theme.spacingS, root.s) : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        if (!root.nextTodayEvent)
                            return "No more events today";
                        const t = (root.nextTodayEvent.time || "").trim();
                        return t ? (t + " · " + root.nextTodayEvent.title) : root.nextTodayEvent.title;
                    }
                    color: root.nextTodayEvent ? root.textPrimary : root.textSecondary
                    font.family: card.tokens.fontText
                    font.weight: root.nextTodayEvent ? Theme.fontWeightMedium : Theme.fontWeight
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                    elide: Text.ElideRight
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                }
            }
        }
    }

    // Layout 3: Medium Month + Up Next Agenda
    Component {
        id: splitLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingM, root.s)

            Loader {
                id: leftMonth
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.floor((parent.width - card.tokens.space(Theme.spacingL + Theme.spacingXS, root.s)) * 0.50)
                sourceComponent: monthGridCore
                onLoaded: {
                    if (item)
                        item.unit = Qt.binding(() => root.s * 0.96);
                }
            }

            Rectangle {
                id: sep
                anchors.left: leftMonth.right
                anchors.leftMargin: card.tokens.space(Theme.spacingM * 0.85, root.s)
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(1, Math.round(Theme.spacingXXS / 2))
                color: root.dividerColor
            }

            Column {
                id: agendaCol
                anchors.left: sep.right
                anchors.leftMargin: card.tokens.space(Theme.spacingM * 0.85, root.s)
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: card.tokens.space(Theme.spacingXS * 1.25, root.s)

                StyledText {
                    width: parent.width
                    text: root.todayEvents.length > 0 ? "TODAY" : "UP NEXT"
                    color: root.todayEvents.length > 0 ? root.accentRed : root.textSecondary
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightBold
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                    font.letterSpacing: Math.max(Theme.spacingXXS * 0.1, Theme.spacingXXS * 0.25 * root.s)
                    wrapMode: Text.NoWrap
                }

                Item {
                    visible: root.upcomingEvents.length === 0
                    width: parent.width
                    height: Math.max(Theme.spacingXL * 1.6, parent.height - card.tokens.space(Theme.spacingXL, root.s))

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        text: "No upcoming events"
                        color: root.textTertiary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.96)
                        wrapMode: Text.WordWrap
                    }
                }

                Repeater {
                    model: root.upcomingEvents

                    Item {
                        id: eventRow
                        required property var modelData
                        width: agendaCol.width
                        height: Math.max(Theme.spacingXL, Math.round(Theme.spacingXL * 1.2 * root.s))

                        Rectangle {
                            id: pill
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: card.tokens.space(Theme.spacingXXS, root.s)
                            anchors.bottomMargin: card.tokens.space(Theme.spacingXXS, root.s)
                            width: Math.max(Theme.spacingXXS, Theme.spacingXS * 0.75 * root.s)
                            radius: width / 2
                            color: eventRow.modelData.color || card.tokens.blue
                            antialiasing: true
                        }

                        Column {
                            anchors.left: pill.right
                            anchors.leftMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0

                            StyledText {
                                width: parent.width
                                text: eventRow.modelData.title || ""
                                color: root.textPrimary
                                font.family: card.tokens.fontText
                                font.weight: Theme.fontWeightMedium
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                                wrapMode: Text.NoWrap
                                elide: Text.ElideRight
                            }

                            StyledText {
                                width: parent.width
                                text: {
                                    const d = root.formatEventDateLabel(eventRow.modelData.date || "");
                                    const t = (eventRow.modelData.time || "").trim();
                                    return d === "TODAY" ? (t || "All day") : (t ? (d + " · " + t) : d);
                                }
                                color: root.textSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.9)
                                font.features: ({ "tnum": 1 })
                                wrapMode: Text.NoWrap
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
