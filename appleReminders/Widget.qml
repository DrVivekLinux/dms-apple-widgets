import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: Math.round(Theme.spacingXL * 14.2)
    property real defaultHeight: Math.round(Theme.spacingXL * 7.5)
    minWidth: Math.round(Theme.spacingXL * 6.7)
    minHeight: Math.round(Theme.spacingXL * 6.7)
    property bool forceSquare: false
    property bool acceptsKeyboardFocus: true

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string listTitle: (root.pluginData.listTitle ?? "Reminders").trim() || "Reminders"
    readonly property string accentKey: root.pluginData.accentColor ?? "blue"
    readonly property bool showCompleted: root.pluginData.showCompleted ?? false
    readonly property bool showAddButton: root.pluginData.showAddButton ?? true

    readonly property string defaultFilePath: Paths.strip(Paths.config) + "/apple-reminders.json"
    readonly property string configuredPath: (root.pluginData.filePath ?? "").trim()
    readonly property string resolvedFilePath: Paths.expandTilde(configuredPath || defaultFilePath)
    readonly property bool isMarkdown: resolvedFilePath.toLowerCase().endsWith(".md")

    readonly property color accentColor: {
        switch (accentKey) {
        case "orange":
            return card.tokens.orange;
        case "red":
            return card.tokens.red;
        case "green":
            return card.tokens.green;
        case "purple":
            return card.tokens.purple;
        default:
            return card.tokens.blue;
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
    readonly property color ringMuted: Theme.withAlpha(textPrimary, 0.35)
    readonly property color hairline: card.tokens.innerHairline(appearance)

    property var tasks: []
    property var mdLines: []
    property var pendingCompleteDeadlines: ({})
    property bool addingTask: false
    property bool isSaving: false
    property string lastSavedRaw: ""
    property int _nextSeq: 1
    property var _ensuredDirs: ({})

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

    function ensureParentDirOnce(filePath) {
        const idx = (filePath || "").lastIndexOf("/");
        if (idx <= 0)
            return;
        const dir = filePath.substring(0, idx);
        if (root._ensuredDirs[dir])
            return;
        root._ensuredDirs[dir] = true;
        Quickshell.execDetached(["mkdir", "-p", dir]);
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
        if (root.isMarkdown)
            return root.mdLines.join("\n");
        const clean = root.tasks.map(t => ({
            id: t.id,
            title: t.title,
            done: !!t.done,
            due: t.due || ""
        }));
        return JSON.stringify(clean, null, 2);
    }

    function saveNow() {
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
        ensureParentDirOnce(resolvedFilePath);
        lastSavedRaw = "";
        dataFile.reload();
    }

    Component.onCompleted: {
        ensureParentDirOnce(resolvedFilePath);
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
            anchors.leftMargin: card.tokens.space(Theme.spacingM * 1.15, root.s)
            anchors.rightMargin: card.tokens.space(Theme.spacingM * 1.15, root.s)
            anchors.topMargin: card.tokens.space(Theme.spacingM, root.s)
            anchors.bottomMargin: card.tokens.space(Theme.spacingM * 0.85, root.s)

            Item {
                id: headerRow
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Math.max(Theme.iconSize, Math.round(Theme.spacingXL * 1.25 * root.s))

                StyledText {
                    anchors.left: parent.left
                    anchors.right: headerRight.left
                    anchors.rightMargin: card.tokens.space(Theme.spacingS, root.s)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.listTitle
                    color: root.accentColor
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightBold
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeLarge, root.s, 1.0)
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Row {
                    id: headerRight
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: card.tokens.space(Theme.spacingS * 0.88, root.s)

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.incompleteCount.toString()
                        color: root.textPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXLarge, root.s, 1.1)
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                    }

                    Rectangle {
                        visible: root.showAddButton
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(Theme.iconSizeMedium, Math.round(Theme.iconSize * 0.92 * root.s))
                        height: width
                        radius: width / 2
                        color: addMouse.containsMouse
                            ? card.tokens.subtleFill(root.appearance, 0.20)
                            : card.tokens.subtleFill(root.appearance, 0.12)
                        antialiasing: true

                        DIcon {
                            anchors.centerIn: parent
                            name: root.addingTask ? "close" : "add"
                            size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.94)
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

            // Inline Quick-Add using DMS DTextField
            Item {
                id: addRow
                visible: root.addingTask
                anchors.top: headerRow.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingXS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                height: visible ? Math.max(Theme.iconSize * 1.16, Math.round(Theme.spacingXL * 1.33 * root.s)) : 0

                Rectangle {
                    id: addCircle
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Theme.iconSizeSmall * 0.94, Math.round(Theme.iconSizeSmall * 1.06 * root.s))
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: Math.max(1.5, Math.round(Theme.spacingXXS * 0.75))
                    border.color: root.accentColor
                    antialiasing: true
                }

                DTextField {
                    id: newTaskInput
                    anchors.left: addCircle.right
                    anchors.leftMargin: card.tokens.space(Theme.spacingS * 1.12, root.s)
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height
                    controlHeight: parent.height
                    fieldHeight: parent.height
                    usePopupTransparency: false
                    backgroundColor: "transparent"
                    normalBorderColor: "transparent"
                    focusedBorderColor: "transparent"
                    borderWidth: 0
                    focusedBorderWidth: 0
                    textColor: root.textPrimary
                    placeholderColor: root.textTertiary
                    placeholderText: "New Reminder…"
                    font.family: card.tokens.fontText
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.04)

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

                    onFocusStateChanged: hasFocus => {
                        if (!hasFocus && text.trim() === "")
                            root.addingTask = false;
                    }
                }

                Rectangle {
                    anchors.left: newTaskInput.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Math.max(1, Math.round(Theme.spacingXXS / 2))
                    color: root.accentColor
                    opacity: 0.45
                }
            }

            Item {
                anchors.top: addRow.visible ? addRow.bottom : headerRow.bottom
                anchors.topMargin: card.tokens.space(Theme.spacingXS, root.s)
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom

                StyledText {
                    visible: root.visibleTasks.length === 0 && !root.addingTask
                    anchors.centerIn: parent
                    text: "All Completed"
                    color: root.textSecondary
                    font.family: card.tokens.fontText
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.04)
                    wrapMode: Text.NoWrap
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
                        height: Math.max(Theme.iconSize * 1.16, textCol.implicitHeight + card.tokens.space(Theme.spacingS * 1.25, root.s))

                        HoverHandler {
                            id: rowHover
                        }

                        Item {
                            id: checkBtn
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.topMargin: card.tokens.space(Theme.spacingXS * 1.25, root.s)
                            width: Math.max(Theme.iconSizeSmall, Math.round(Theme.iconSizeSmall * 1.12 * root.s))
                            height: width

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.width: Math.max(1.5, Math.round(Theme.spacingXXS * 0.75))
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
                                anchors.margins: -card.tokens.space(Theme.spacingXS, root.s)
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleTask(taskRow.modelData)
                            }
                        }

                        Column {
                            id: textCol
                            anchors.left: checkBtn.right
                            anchors.leftMargin: card.tokens.space(Theme.spacingS * 1.12, root.s)
                            anchors.right: delBtn.left
                            anchors.rightMargin: card.tokens.space(Theme.spacingXS, root.s)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            StyledText {
                                width: parent.width
                                text: taskRow.modelData.title
                                color: taskRow.visuallyDone ? root.textSecondary : root.textPrimary
                                opacity: taskRow.visuallyDone ? 0.65 : 1.0
                                font.family: card.tokens.fontText
                                font.weight: Theme.fontWeight
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.02)
                                font.strikeout: taskRow.visuallyDone
                                elide: Text.ElideRight
                                wrapMode: root.isWide ? Text.NoWrap : Text.WordWrap
                                maximumLineCount: root.isWide ? 1 : 2
                            }

                            StyledText {
                                visible: taskRow.dueLabel !== ""
                                width: parent.width
                                text: taskRow.dueLabel
                                color: taskRow.overdue ? card.tokens.red : root.textSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.98)
                                font.features: ({ "tnum": 1 })
                                wrapMode: Text.NoWrap
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        Item {
                            id: delBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(Theme.iconSizeSmall * 1.12, Math.round(Theme.iconSizeMedium * root.s))
                            height: width
                            opacity: taskRow.hovered ? 1.0 : 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: 120 }
                            }

                            DIcon {
                                anchors.centerIn: parent
                                name: "close"
                                size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.88)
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

                        Rectangle {
                            visible: taskRow.index < root.visibleTasks.length - 1
                            anchors.left: textCol.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: root.hairline
                        }
                    }

                    DScrollbar {
                        targetFlickable: taskList
                    }
                }
            }
        }
    }
}
