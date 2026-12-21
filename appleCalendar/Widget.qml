import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: 180
    property real defaultHeight: 180
    minWidth: 140
    minHeight: 140
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: false

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string layout: root.pluginData.layout ?? "month" // "month" | "date" | "split"
    readonly property bool weekStartMonday: root.pluginData.weekStartMonday ?? false
    readonly property bool isDark: appearance !== "light"
    readonly property string effectiveLayout: (layout === "split" || width >= height * 1.55) ? "split" : layout

    readonly property real s: effectiveLayout === "split"
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((effectiveLayout === "split" ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)

    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color weekendText: isDark ? Qt.rgba(235 / 255, 235 / 255, 245 / 255, 0.45) : Qt.rgba(60 / 255, 60 / 255, 67 / 255, 0.45)
    readonly property color accentRed: card.tokens.red
    readonly property color dividerColor: card.tokens.innerHairline(appearance)

    property date now: clock.date ?? new Date()
    readonly property int currentYear: now.getFullYear()
    readonly property int currentMonth: now.getMonth()
    readonly property int currentDay: now.getDate()
    readonly property string todayKey: formatDateKey(currentYear, currentMonth, currentDay)

    property var events: []
    readonly property var todayEvents: filterEventsForDate(todayKey)
    readonly property var nextTodayEvent: {
        const hh = pad2(now.getHours());
        const mm = pad2(now.getMinutes());
        const nowTime = hh + ":" + mm;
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
        const firstDay = new Date(currentYear, currentMonth, 1).getDay(); // 0=Sun..6=Sat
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
                root.events = [];
                return;
            }
            const parsed = JSON.parse(raw);
            root.events = Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            root.events = [];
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
        onLoadFailed: root.events = []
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
            spacing: Math.max(2, 3.5 * unit)

            // Month title
            Text {
                width: parent.width
                text: root.now.toLocaleDateString(Qt.locale(), "MMMM").toUpperCase()
                color: root.accentRed
                font.family: card.tokens.fontDisplay
                font.weight: Font.Bold
                font.pixelSize: Math.max(9, Math.round(11.5 * gridCol.unit))
                font.letterSpacing: Math.max(0.2, 0.45 * gridCol.unit)
                elide: Text.ElideRight
            }

            // Weekday header row
            Row {
                width: parent.width

                Repeater {
                    model: root.weekdayLabels

                    Text {
                        id: dayHeader
                        required property int index
                        required property string modelData
                        readonly property bool isWeekend: root.weekStartMonday
                            ? (index === 5 || index === 6)
                            : (index === 0 || index === 6)

                        width: gridCol.width / 7
                        height: Math.max(10, Math.round(13 * gridCol.unit))
                        text: modelData
                        color: isWeekend ? root.weekendText : root.textPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(7.5, Math.round(9.2 * gridCol.unit))
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            // 6-row date grid
            Grid {
                id: daysGrid
                width: parent.width
                columns: 7
                readonly property real cellW: width / 7
                readonly property real availH: Math.max(60, gridCol.height - (Math.max(9, Math.round(11.5 * gridCol.unit)) + Math.max(10, Math.round(13 * gridCol.unit)) + gridCol.spacing * 2 + 4 * gridCol.unit))
                readonly property real cellH: Math.min(cellW * 1.05, availH / 6)

                Repeater {
                    model: root.calendarCells

                    Item {
                        id: dayCell
                        required property var modelData
                        width: daysGrid.cellW
                        height: daysGrid.cellH

                        readonly property real badgeSize: Math.max(12, Math.min(width, height) * 0.96)

                        Rectangle {
                            visible: dayCell.modelData.isToday
                            anchors.centerIn: parent
                            width: dayCell.badgeSize
                            height: dayCell.badgeSize
                            radius: width / 2
                            color: root.accentRed
                            antialiasing: true
                        }

                        Text {
                            visible: dayCell.modelData.inMonth
                            anchors.centerIn: parent
                            text: dayCell.modelData.day > 0 ? dayCell.modelData.day.toString() : ""
                            color: dayCell.modelData.isToday
                                ? "#FFFFFF"
                                : (dayCell.modelData.isWeekend ? root.weekendText : root.textPrimary)
                            font.family: card.tokens.fontRounded
                            font.weight: dayCell.modelData.isToday ? Font.Bold : Font.DemiBold
                            font.pixelSize: Math.max(7.5, Math.round(9.6 * gridCol.unit))
                            font.features: ({ "tnum": 1 })
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        Rectangle {
                            visible: dayCell.modelData.inMonth && !dayCell.modelData.isToday && dayCell.modelData.hasEvent
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Math.max(0.5, 0.8 * gridCol.unit)
                            width: Math.max(2, 2.5 * gridCol.unit)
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
            anchors.margins: Math.round(14 * root.s)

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
            anchors.margins: Math.round(16 * root.s)

            Column {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Math.max(1, 2 * root.s)

                Text {
                    width: parent.width
                    text: root.now.toLocaleDateString(Qt.locale(), "dddd").toUpperCase()
                    color: root.accentRed
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(10, Math.round(12.5 * root.s))
                    font.letterSpacing: Math.max(0.3, 0.6 * root.s)
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root.currentDay.toString()
                    color: root.textPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Light
                    font.pixelSize: Math.max(42, Math.round(68 * root.s))
                    font.features: ({ "tnum": 1 })
                    topPadding: -Math.round(4 * root.s)
                }
            }

            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: Math.round(6 * root.s)

                Rectangle {
                    visible: root.nextTodayEvent !== null
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(2.5, 3 * root.s)
                    height: Math.max(14, 18 * root.s)
                    radius: width / 2
                    color: root.nextTodayEvent?.color || card.tokens.blue
                    antialiasing: true
                }

                Text {
                    width: parent.width - (root.nextTodayEvent !== null ? Math.round(9 * root.s) : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        if (!root.nextTodayEvent)
                            return "No more events today";
                        const t = (root.nextTodayEvent.time || "").trim();
                        return t ? (t + " · " + root.nextTodayEvent.title) : root.nextTodayEvent.title;
                    }
                    color: root.nextTodayEvent ? root.textPrimary : root.textSecondary
                    font.family: card.tokens.fontText
                    font.weight: root.nextTodayEvent ? Font.DemiBold : Font.Normal
                    font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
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
            anchors.margins: Math.round(14 * root.s)

            Loader {
                id: leftMonth
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.floor((parent.width - Math.round(20 * root.s)) * 0.50)
                sourceComponent: monthGridCore
                onLoaded: {
                    if (item)
                        item.unit = Qt.binding(() => root.s * 0.96);
                }
            }

            Rectangle {
                id: sep
                anchors.left: leftMonth.right
                anchors.leftMargin: Math.round(10 * root.s)
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: root.dividerColor
            }

            Column {
                id: agendaCol
                anchors.left: sep.right
                anchors.leftMargin: Math.round(10 * root.s)
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: Math.round(5 * root.s)

                Text {
                    width: parent.width
                    text: root.todayEvents.length > 0 ? "TODAY" : "UP NEXT"
                    color: root.todayEvents.length > 0 ? root.accentRed : root.textSecondary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
                    font.letterSpacing: Math.max(0.2, 0.5 * root.s)
                }

                Item {
                    visible: root.upcomingEvents.length === 0
                    width: parent.width
                    height: Math.max(40, parent.height - Math.round(22 * root.s))

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        text: "No upcoming events"
                        color: root.textTertiary
                        font.family: card.tokens.fontText
                        font.weight: Font.Medium
                        font.pixelSize: Math.max(9.5, Math.round(11.5 * root.s))
                        wrapMode: Text.WordWrap
                    }
                }

                Repeater {
                    model: root.upcomingEvents

                    Item {
                        id: eventRow
                        required property var modelData
                        width: agendaCol.width
                        height: Math.max(24, Math.round(29 * root.s))

                        Rectangle {
                            id: pill
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: Math.round(2 * root.s)
                            anchors.bottomMargin: Math.round(2 * root.s)
                            width: Math.max(2.5, 3 * root.s)
                            radius: width / 2
                            color: eventRow.modelData.color || card.tokens.blue
                            antialiasing: true
                        }

                        Column {
                            anchors.left: pill.right
                            anchors.leftMargin: Math.round(6 * root.s)
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0

                            Text {
                                width: parent.width
                                text: eventRow.modelData.title || ""
                                color: root.textPrimary
                                font.family: card.tokens.fontText
                                font.weight: Font.DemiBold
                                font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: {
                                    const d = root.formatEventDateLabel(eventRow.modelData.date || "");
                                    const t = (eventRow.modelData.time || "").trim();
                                    return d === "TODAY" ? (t || "All day") : (t ? (d + " · " + t) : d);
                                }
                                color: root.textSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: Math.max(7.5, Math.round(9 * root.s))
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
