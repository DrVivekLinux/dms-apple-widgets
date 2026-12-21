import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: 340
    property real defaultHeight: 180
    minWidth: 160
    minHeight: 160
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: true

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string listTitle: (root.pluginData.listTitle ?? "Reminders").trim() || "Reminders"
    readonly property string accentKey: root.pluginData.accentColor ?? "blue"
    readonly property bool showCompleted: root.pluginData.showCompleted ?? false
    readonly property bool showAddButton: root.pluginData.showAddButton ?? true
    readonly property bool isDark: appearance !== "light"

    readonly property string defaultFilePath: Paths.strip(Paths.config) + "/apple-reminders.json"
    readonly property string configuredPath: (root.pluginData.filePath ?? "").trim()
    readonly property string resolvedFilePath: Paths.expandTilde(configuredPath || defaultFilePath)
    readonly property bool isMarkdown: resolvedFilePath.toLowerCase().endsWith(".md")

    readonly property color accentColor: {
        switch (accentKey) {
        case "orange":
            return "#FF9F0A";
        case "red":
            return "#FF453A";
        case "green":
            return "#30D158";
        case "purple":
            return "#BF5AF2";
        default:
            return "#0A84FF";
        }
    }

    readonly property bool isWide: width >= height * 1.45
    readonly property real s: isWide
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((isWide ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)

    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color ringMuted: isDark ? "#59EBEBF5" : "#403C3C43"
    readonly property color hairline: isDark ? "#14FFFFFF" : "#14000000"

    property var tasks: []
    property var mdLines: []
    property var pendingCompleteDeadlines: ({})
    property bool addingTask: false
    property bool isSaving: false
    property string lastSavedRaw: ""
    property int _nextSeq: 1

    readonly property int incompleteCount: {
        let count = 0;
        for (let i = 0; i < tasks.length; i++) {
            const t = tasks[i];
            if (!t.done && !pendingCompleteDeadlines[t.id])
                count++;
        }
        return count;
    }

    readonly property var visibleTasks: {
        if (showCompleted)
            return tasks;
        return tasks.filter(t => !t.done || !!pendingCompleteDeadlines[t.id]);
    }

    readonly property string todayKey: {
        const d = new Date();
        const pad = n => n < 10 ? "0" + n : String(n);
        return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
    }

    function ensureParentDir(filePath) {
        const idx = (filePath || "").lastIndexOf("/");
        if (idx > 0)
            Quickshell.execDetached(["mkdir", "-p", filePath.substring(0, idx)]);
    }

    function isOverdue(dueStr, isDone) {
        if (isDone || !dueStr)
            return false;
        const m = String(dueStr).trim().match(/^(\d{4}-\d{2}-\d{2})/);
        if (!m)
            return false;
        return m[1] < root.todayKey;
    }

    function formatDue(dueStr) {
        if (!dueStr)
            return "";
        const raw = String(dueStr).trim();
        const m = raw.match(/^(\d{4})-(\d{2})-(\d{2})(?:\s+(.*))?$/);
        if (!m)
            return raw;
        const key = m[1] + "-" + m[2] + "-" + m[3];
        const timePart = (m[4] || "").trim();
        let label;
        if (key === root.todayKey) {
            label = "Today";
        } else {
            const d = new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10));
            label = d.toLocaleDateString(Qt.locale(), "MMM d");
        }
        return timePart ? (label + ", " + timePart) : label;
    }

    function parseContent(raw) {
        const content = raw ?? "";
        if (root.isSaving || saveCooldownTimer.running)
            return;
        if (content === root.lastSavedRaw && root.tasks.length > 0)
            return;
        root.lastSavedRaw = content;

        if (root.isMarkdown) {
            const lines = content ? content.split(/\r?\n/) : [];
            root.mdLines = lines;
            const parsed = [];
            const re = /^(\s*-\s+\[)([ xX])(\]\s*)(.*)$/;
            for (let i = 0; i < lines.length; i++) {
                const m = lines[i].match(re);
                if (!m)
                    continue;
                parsed.push({
                    id: "md-" + i,
                    lineIndex: i,
                    prefix: m[1],
                    suffix: m[3],
                    title: m[4],
                    done: m[2].toLowerCase() === "x",
                    due: ""
                });
            }
            root.tasks = parsed;
            return;
        }

        try {
            if (!content.trim()) {
                root.tasks = [];
                return;
            }
            const arr = JSON.parse(content);
            if (!Array.isArray(arr)) {
                root.tasks = [];
                return;
            }
            root.tasks = arr.map((item, idx) => ({
                id: item.id !== undefined ? String(item.id) : ("r-" + idx + "-" + Date.now()),
                title: String(item.title ?? ""),
                done: !!item.done,
                due: item.due ? String(item.due) : ""
            })).filter(t => t.title.length > 0);
        } catch (e) {
            root.tasks = [];
        }
    }

    function serializeContent() {
        if (root.isMarkdown) {
            return root.mdLines.join("\n");
        }
        const clean = root.tasks.map(t => ({
            id: t.id,
            title: t.title,
            done: !!t.done,
            due: t.due || ""
        }));
        return JSON.stringify(clean, null, 2);
    }

    function saveNow() {
        ensureParentDir(root.resolvedFilePath);
        const raw = serializeContent();
        root.isSaving = true;
        root.lastSavedRaw = raw;
        dataFile.setText(raw);
        saveCooldownTimer.restart();
    }

    function addTask(titleText) {
        const cleanTitle = (titleText || "").trim();
        if (!cleanTitle)
            return;

        if (root.isMarkdown) {
            const lines = root.mdLines.slice();
            lines.push("- [ ] " + cleanTitle);
            root.mdLines = lines;
            const newIdx = lines.length - 1;
            const nextTasks = root.tasks.slice();
            nextTasks.push({
                id: "md-" + newIdx,
                lineIndex: newIdx,
                prefix: "- [",
                suffix: "] ",
                title: cleanTitle,
                done: false,
                due: ""
            });
            root.tasks = nextTasks;
        } else {
            const newId = "r-" + Date.now() + "-" + (root._nextSeq++);
            const nextTasks = root.tasks.slice();
            nextTasks.push({
                id: newId,
                title: cleanTitle,
                done: false,
                due: ""
            });
            root.tasks = nextTasks;
        }
        saveNow();
    }

    function setTaskDone(taskId, doneState) {
        const nextTasks = root.tasks.slice();
        const nextLines = root.isMarkdown ? root.mdLines.slice() : null;
        let changed = false;
        for (let i = 0; i < nextTasks.length; i++) {
            if (nextTasks[i].id !== taskId)
                continue;
            const updated = Object.assign({}, nextTasks[i], { done: doneState });
            nextTasks[i] = updated;
            if (root.isMarkdown && nextLines && updated.lineIndex >= 0 && updated.lineIndex < nextLines.length) {
                nextLines[updated.lineIndex] = updated.prefix + (doneState ? "x" : " ") + updated.suffix + updated.title;
            }
            changed = true;
            break;
        }
        if (!changed)
            return;
        root.tasks = nextTasks;
        if (nextLines)
            root.mdLines = nextLines;
        saveNow();
    }

    function toggleTask(task) {
        if (!task)
            return;
        const id = task.id;
        // Undo pending completion immediately
        if (root.pendingCompleteDeadlines[id]) {
            const copy = Object.assign({}, root.pendingCompleteDeadlines);
            delete copy[id];
            root.pendingCompleteDeadlines = copy;
            return;
        }
        if (root.showCompleted || task.done) {
            setTaskDone(id, !task.done);
            return;
        }
        // Grace-period completion (750ms) so user can undo before it disappears
        const copy = Object.assign({}, root.pendingCompleteDeadlines);
        copy[id] = Date.now() + 750;
        root.pendingCompleteDeadlines = copy;
    }

    function deleteTask(task) {
        if (!task)
            return;
        const id = task.id;
        if (root.pendingCompleteDeadlines[id]) {
            const copy = Object.assign({}, root.pendingCompleteDeadlines);
            delete copy[id];
            root.pendingCompleteDeadlines = copy;
        }
        if (root.isMarkdown) {
            const removeIdx = task.lineIndex;
            const nextLines = root.mdLines.filter((_, idx) => idx !== removeIdx);
            root.mdLines = nextLines;
            const rebuilt = [];
            const re = /^(\s*-\s+\[)([ xX])(\]\s*)(.*)$/;
            for (let i = 0; i < nextLines.length; i++) {
                const m = nextLines[i].match(re);
                if (!m)
                    continue;
                rebuilt.push({
                    id: "md-" + i,
                    lineIndex: i,
                    prefix: m[1],
                    suffix: m[3],
                    title: m[4],
                    done: m[2].toLowerCase() === "x",
                    due: ""
                });
            }
            root.tasks = rebuilt;
        } else {
            root.tasks = root.tasks.filter(t => t.id !== id);
        }
        saveNow();
    }

    onResolvedFilePathChanged: {
        pendingCompleteDeadlines = {};
        ensureParentDir(resolvedFilePath);
        lastSavedRaw = "";
        dataFile.reload();
    }

    Component.onCompleted: {
        ensureParentDir(resolvedFilePath);
    }

    FileView {
        id: dataFile
        path: root.resolvedFilePath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onLoaded: root.parseContent(text())
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) {
                root.tasks = [];
                root.mdLines = [];
                root.lastSavedRaw = "";
            }
        }
        onSaved: {
            root.isSaving = false;
            saveCooldownTimer.restart();
        }
        onSaveFailed: {
            root.isSaving = false;
        }
        onFileChanged: {
            if (!root.isSaving && !saveCooldownTimer.running)
                reload();
        }
    }

    Timer {
        id: saveCooldownTimer
        interval: 300
        repeat: false
        onTriggered: root.isSaving = false
    }

    Timer {
        id: graceTimer
        interval: 100
        repeat: true
        running: Object.keys(root.pendingCompleteDeadlines).length > 0
        onTriggered: {
            const now = Date.now();
            const map = root.pendingCompleteDeadlines;
            const remaining = {};
            const toFinish = [];
            for (const id in map) {
                if (now >= map[id])
                    toFinish.push(id);
                else
                    remaining[id] = map[id];
            }
            if (toFinish.length > 0) {
                root.pendingCompleteDeadlines = remaining;
                for (let i = 0; i < toFinish.length; i++)
                    root.setTaskDone(toFinish[i], true);
            }
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

        Item {
            anchors.fill: parent
            anchors.leftMargin: Math.round(14 * root.s)
            anchors.rightMargin: Math.round(14 * root.s)
            anchors.topMargin: Math.round(12 * root.s)
            anchors.bottomMargin: Math.round(10 * root.s)

            // Header row: colored title left, count + "+" button right
            Item {
                id: headerRow
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(26, Math.round(30 * root.s))

                Text {
                    anchors.left: parent.left
                    anchors.right: headerRight.left
                    anchors.rightMargin: Math.round(8 * root.s)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.listTitle
                    color: root.accentColor
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(13, Math.round(16 * root.s))
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Row {
                    id: headerRight
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(7 * root.s)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.incompleteCount.toString()
                        color: root.textPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(17, Math.round(22 * root.s))
                        font.features: ({ "tnum": 1 })
                    }

                    Rectangle {
                        visible: root.showAddButton
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(20, Math.round(22 * root.s))
                        height: width
                        radius: width / 2
                        color: addMouse.containsMouse
                            ? (root.isDark ? "#33FFFFFF" : "#1F000000")
                            : (root.isDark ? "#1FFFFFFF" : "#12000000")
                        antialiasing: true

                        DIcon {
                            anchors.centerIn: parent
                            name: root.addingTask ? "close" : "add"
                            size: Math.max(13, Math.round(15 * root.s))
                            color: root.accentColor
                        }

                        MouseArea {
                            id: addMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.addingTask = !root.addingTask;
                                if (root.addingTask)
                                    Qt.callLater(() => newTaskInput.forceActiveFocus());
                            }
                        }
                    }
                }
            }

            // Inline Quick-Add input row
            Item {
                id: addRow
                visible: root.addingTask
                anchors.top: headerRow.bottom
                anchors.topMargin: Math.round(4 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: visible ? Math.max(28, Math.round(32 * root.s)) : 0

                Rectangle {
                    id: addCircle
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(15, Math.round(17 * root.s))
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 1.5
                    border.color: root.accentColor
                    antialiasing: true
                }

                TextField {
                    id: newTaskInput
                    anchors.left: addCircle.right
                    anchors.leftMargin: Math.round(9 * root.s)
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    padding: 0
                    background: null
                    color: root.textPrimary
                    selectionColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.35)
                    selectedTextColor: root.textPrimary
                    placeholderText: "New Reminder…"
                    placeholderTextColor: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: Math.max(11, Math.round(12.5 * root.s))

                    onAccepted: {
                        if (text.trim() !== "") {
                            root.addTask(text);
                            text = "";
                        } else {
                            root.addingTask = false;
                        }
                    }

                    Keys.onEscapePressed: {
                        text = "";
                        root.addingTask = false;
                    }

                    onActiveFocusChanged: {
                        if (!activeFocus && text.trim() === "")
                            root.addingTask = false;
                    }
                }

                Rectangle {
                    anchors.left: newTaskInput.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: root.accentColor
                    opacity: 0.45
                }
            }

            // Task list container
            Item {
                anchors.top: addRow.visible ? addRow.bottom : headerRow.bottom
                anchors.topMargin: Math.round(4 * root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom

                Text {
                    visible: root.visibleTasks.length === 0 && !root.addingTask
                    anchors.centerIn: parent
                    text: "All Completed"
                    color: root.textSecondary
                    font.family: card.tokens.fontText
                    font.weight: Font.Medium
                    font.pixelSize: Math.max(11, Math.round(12.5 * root.s))
                }

                ListView {
                    id: taskList
                    visible: root.visibleTasks.length > 0
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.visibleTasks

                    delegate: Item {
                        id: taskRow
                        required property int index
                        required property var modelData
                        readonly property bool isPending: !!root.pendingCompleteDeadlines[modelData.id]
                        readonly property bool visuallyDone: !!modelData.done || isPending
                        readonly property bool overdue: root.isOverdue(modelData.due, visuallyDone)
                        readonly property string dueLabel: root.formatDue(modelData.due)
                        readonly property bool hovered: rowHover.hovered || checkMouse.containsMouse || delMouse.containsMouse

                        width: taskList.width
                        height: Math.max(28, textCol.implicitHeight + Math.round(10 * root.s))

                        HoverHandler {
                            id: rowHover
                        }

                        // Circular Apple Reminders checkbox
                        Item {
                            id: checkBtn
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.topMargin: Math.round(5 * root.s)
                            width: Math.max(16, Math.round(18 * root.s))
                            height: width

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.width: 1.5
                                border.color: taskRow.visuallyDone ? root.accentColor : root.ringMuted
                                antialiasing: true

                                Behavior on border.color {
                                    ColorAnimation { duration: 150 }
                                }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.round(parent.width * 0.58)
                                height: width
                                radius: width / 2
                                color: root.accentColor
                                scale: taskRow.visuallyDone ? 1.0 : 0.0
                                opacity: taskRow.visuallyDone ? 1.0 : 0.0
                                antialiasing: true

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: 180
                                        easing.type: Easing.OutBack
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation { duration: 140 }
                                }
                            }

                            MouseArea {
                                id: checkMouse
                                anchors.fill: parent
                                anchors.margins: -Math.round(4 * root.s)
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleTask(taskRow.modelData)
                            }
                        }

                        // Title + optional due/subtext
                        Column {
                            id: textCol
                            anchors.left: checkBtn.right
                            anchors.leftMargin: Math.round(9 * root.s)
                            anchors.right: delBtn.left
                            anchors.rightMargin: Math.round(4 * root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                width: parent.width
                                text: taskRow.modelData.title
                                color: taskRow.visuallyDone ? root.textSecondary : root.textPrimary
                                opacity: taskRow.visuallyDone ? 0.65 : 1.0
                                font.family: card.tokens.fontText
                                font.weight: Font.Normal
                                font.pixelSize: Math.max(10.5, Math.round(12.2 * root.s))
                                font.strikeout: taskRow.visuallyDone
                                elide: Text.ElideRight
                                wrapMode: root.isWide ? Text.NoWrap : Text.WordWrap
                                maximumLineCount: root.isWide ? 1 : 2
                            }

                            Text {
                                visible: taskRow.dueLabel !== ""
                                width: parent.width
                                text: taskRow.dueLabel
                                color: taskRow.overdue ? card.tokens.red : root.textSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: Math.max(8.5, Math.round(9.8 * root.s))
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        // Subtle hover delete button
                        Item {
                            id: delBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(18, Math.round(20 * root.s))
                            height: width
                            opacity: taskRow.hovered ? 1.0 : 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: 120 }
                            }

                            DIcon {
                                anchors.centerIn: parent
                                name: "close"
                                size: Math.max(12, Math.round(14 * root.s))
                                color: delMouse.containsMouse ? card.tokens.red : root.textTertiary
                            }

                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: taskRow.hovered
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleteTask(taskRow.modelData)
                            }
                        }

                        // Indented hairline aligned under task text (not under circle)
                        Rectangle {
                            visible: taskRow.index < root.visibleTasks.length - 1
                            anchors.left: textCol.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: root.hairline
                        }
                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }
                }
            }
        }
    }
}
