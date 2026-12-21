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
    readonly property string mode: root.pluginData.mode ?? "note" // "note" | "folder"
    readonly property bool showRuledLines: root.pluginData.showRuledLines ?? false
    readonly property bool isDark: appearance !== "light"

    readonly property string defaultFolder: Paths.strip(Paths.config) + "/apple-notes"
    readonly property string defaultNote: defaultFolder + "/QuickNote.md"
    readonly property string configuredNotePath: (root.pluginData.notePath ?? "").trim()
    readonly property string configuredFolderPath: (root.pluginData.folderPath ?? "").trim()
    readonly property string resolvedNotePath: Paths.expandTilde(configuredNotePath || defaultNote)
    readonly property string resolvedFolderPath: Paths.expandTilde(configuredFolderPath || defaultFolder)

    property string activeFolderFile: ""
    property bool viewingFolderNote: false
    readonly property bool showingEditor: mode === "note" || viewingFolderNote
    readonly property string activeFilePath: mode === "note" ? resolvedNotePath : activeFolderFile

    readonly property bool isWide: width >= height * 1.45
    readonly property real s: isWide
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((isWide ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)
    readonly property real headerHeight: Math.max(32, Math.round(38 * s))

    readonly property color bodyBg: isDark ? "#E61C1C1E" : "#F5FFFFFF"
    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color hairline: isDark ? "#14FFFFFF" : "#14000000"
    readonly property color ruledLineColor: isDark ? "#14FFFFFF" : "#12000000"
    readonly property color headerDivider: isDark ? "#408A6200" : "#29000000"

    property string editorText: ""
    property string lastSavedContent: ""
    property bool isDirty: false
    property bool isSaving: false
    property bool suppressTextChange: false
    property bool editorHasFocus: false
    property var folderEntries: []
    property string pendingDeletePath: ""

    readonly property string _scanProcId: "appleNotes-scan-" + (root.instanceId || "default")

    readonly property string derivedNoteTitle: {
        const lines = (editorText || "").split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
            const trimmed = lines[i].trim();
            if (!trimmed)
                continue;
            const stripped = trimmed.replace(/^#+\s*/, "").trim();
            if (stripped)
                return stripped;
        }
        if (mode === "folder" && activeFolderFile) {
            const base = activeFolderFile.split("/").pop() || "";
            return base.replace(/\.(md|txt)$/i, "") || "Untitled";
        }
        return "Quick Note";
    }

    readonly property string headerTitle: showingEditor ? derivedNoteTitle : "Notes"

    readonly property string _scanScript: "
import os, sys, json
folder = sys.argv[1]
if not os.path.isdir(folder):
    print('[]')
    sys.exit(0)
items = []
for name in os.listdir(folder):
    if not name.lower().endswith(('.md', '.txt')):
        continue
    full = os.path.join(folder, name)
    if not os.path.isfile(full):
        continue
    try:
        st = os.stat(full)
        with open(full, 'r', encoding='utf-8', errors='replace') as f:
            raw = f.read(2048)
    except OSError:
        continue
    lines = [ln.strip() for ln in raw.splitlines() if ln.strip()]
    title = ''
    snippet = ''
    if lines:
        title = lines[0].lstrip('#').strip() or os.path.splitext(name)[0]
        if len(lines) > 1:
            snippet = lines[1].lstrip('#').strip()
    else:
        title = os.path.splitext(name)[0]
    items.append({'path': full, 'name': name, 'title': title, 'snippet': snippet, 'mtime': int(st.st_mtime * 1000)})
items.sort(key=lambda x: x['mtime'], reverse=True)
print(json.dumps(items[:40]))
"

    function ensureParentDir(filePath) {
        const idx = (filePath || "").lastIndexOf("/");
        if (idx > 0) {
            Quickshell.execDetached(["mkdir", "-p", filePath.substring(0, idx)]);
        }
    }

    function ensureStorageReady() {
        Quickshell.execDetached(["mkdir", "-p", root.resolvedFolderPath]);
        if (root.mode === "note")
            ensureParentDir(root.resolvedNotePath);
    }

    function formatRelativeDate(epochMs) {
        if (!epochMs)
            return "";
        const d = new Date(epochMs);
        const now = new Date();
        const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        const noteStart = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
        const diffDays = Math.round((todayStart - noteStart) / 86400000);
        if (diffDays === 0)
            return "Today";
        if (diffDays === 1)
            return "Yesterday";
        return d.toLocaleDateString(Qt.locale(), "MMM d");
    }

    function applyLoadedContent(raw) {
        const content = raw ?? "";
        if (root.isSaving || saveCooldownTimer.running)
            return;
        if (content === root.lastSavedContent && content === root.editorText)
            return;
        if (root.editorHasFocus && root.isDirty)
            return;
        root.suppressTextChange = true;
        root.editorText = content;
        root.lastSavedContent = content;
        root.isDirty = false;
        root.suppressTextChange = false;
    }

    function saveNow() {
        if (!root.showingEditor || !root.activeFilePath)
            return;
        autosaveTimer.stop();
        ensureParentDir(root.activeFilePath);
        root.isSaving = true;
        root.lastSavedContent = root.editorText;
        root.isDirty = false;
        noteFile.setText(root.editorText);
        saveCooldownTimer.restart();
    }

    function scanFolder() {
        ensureStorageReady();
        Proc.runCommand(root._scanProcId, ["python3", "-c", root._scanScript, root.resolvedFolderPath], (out, code) => {
            if (code !== 0 || !out || !out.trim())
                return;
            try {
                const parsed = JSON.parse(out);
                root.folderEntries = Array.isArray(parsed) ? parsed : [];
            } catch (e) {
                root.folderEntries = [];
            }
        }, 50, 5000, root);
    }

    function openFolderNote(filePath) {
        if (!filePath)
            return;
        root.activeFolderFile = filePath;
        root.viewingFolderNote = true;
        root.suppressTextChange = true;
        root.editorText = "";
        root.lastSavedContent = "";
        root.isDirty = false;
        root.suppressTextChange = false;
        noteFile.reload();
    }

    function backToFolderList() {
        if (root.isDirty)
            root.saveNow();
        root.pendingDeletePath = "";
        deleteConfirmTimer.stop();
        root.viewingFolderNote = false;
        root.editorHasFocus = false;
        root.scanFolder();
    }

    function createNewNote() {
        ensureStorageReady();
        const d = new Date();
        const pad = n => n < 10 ? "0" + n : String(n);
        const stamp = d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
            + "-" + pad(d.getHours()) + pad(d.getMinutes()) + pad(d.getSeconds());
        const filePath = root.resolvedFolderPath + "/Note-" + stamp + ".md";
        root.activeFolderFile = filePath;
        root.viewingFolderNote = true;
        root.suppressTextChange = true;
        root.editorText = "";
        root.lastSavedContent = "";
        root.isDirty = false;
        root.suppressTextChange = false;
        root.isSaving = true;
        noteFile.setText("");
        saveCooldownTimer.restart();
    }

    function openExternal() {
        const target = root.showingEditor ? root.activeFilePath : root.resolvedFolderPath;
        if (!target)
            return;
        Quickshell.execDetached(["xdg-open", target]);
    }

    function requestDeleteNote(filePath) {
        if (!filePath)
            return;
        if (root.pendingDeletePath !== filePath) {
            root.pendingDeletePath = filePath;
            deleteConfirmTimer.restart();
            return;
        }
        deleteConfirmTimer.stop();
        root.pendingDeletePath = "";
        deleteNoteNow(filePath);
    }

    function deleteNoteNow(filePath) {
        if (!filePath || root.mode !== "folder")
            return;
        const folderPrefix = root.resolvedFolderPath.endsWith("/")
            ? root.resolvedFolderPath
            : (root.resolvedFolderPath + "/");
        if (!filePath.startsWith(folderPrefix))
            return;
        const deletingActive = root.viewingFolderNote && root.activeFolderFile === filePath;
        if (deletingActive) {
            autosaveTimer.stop();
            root.isDirty = false;
            root.isSaving = false;
            root.editorHasFocus = false;
            root.viewingFolderNote = false;
            root.activeFolderFile = "";
            root.suppressTextChange = true;
            root.editorText = "";
            root.lastSavedContent = "";
            root.suppressTextChange = false;
        }
        root.folderEntries = root.folderEntries.filter(e => e.path !== filePath);
        Quickshell.execDetached(["rm", "-f", "--", filePath]);
        deleteRescanTimer.restart();
    }

    onModeChanged: {
        if (mode === "note") {
            viewingFolderNote = false;
            ensureStorageReady();
            noteFile.reload();
        } else {
            viewingFolderNote = false;
            scanFolder();
        }
    }

    onResolvedNotePathChanged: {
        if (mode === "note") {
            ensureStorageReady();
            noteFile.reload();
        }
    }

    onResolvedFolderPathChanged: {
        if (mode === "folder")
            scanFolder();
    }

    Component.onCompleted: {
        ensureStorageReady();
        if (mode === "folder")
            scanFolder();
    }

    Component.onDestruction: {
        if (root.isDirty)
            root.saveNow();
        Proc.release(root._scanProcId);
    }

    FileView {
        id: noteFile
        path: root.showingEditor ? root.activeFilePath : ""
        watchChanges: root.showingEditor
        atomicWrites: true
        printErrors: false
        onLoaded: root.applyLoadedContent(text())
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound && root.showingEditor && !root.isDirty && !root.editorHasFocus) {
                root.applyLoadedContent("");
            }
        }
        onSaved: {
            root.isSaving = false;
            saveCooldownTimer.restart();
            if (root.mode === "folder")
                root.scanFolder();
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
        id: autosaveTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (root.isDirty)
                root.saveNow();
        }
    }

    Timer {
        id: saveCooldownTimer
        interval: 300
        repeat: false
        onTriggered: root.isSaving = false
    }

    Timer {
        id: folderRefreshTimer
        interval: 15000
        repeat: true
        running: root.mode === "folder" && !root.viewingFolderNote
        onTriggered: root.scanFolder()
    }

    Timer {
        id: deleteConfirmTimer
        interval: 3000
        repeat: false
        onTriggered: root.pendingDeletePath = ""
    }

    Timer {
        id: deleteRescanTimer
        interval: 180
        repeat: false
        onTriggered: root.scanFolder()
    }

    component HeaderIconBtn: Item {
        id: hBtn
        property string iconName: ""
        property real iconSize: Math.max(14, Math.round(16 * root.s))
        property color tintColor: "#FFFFFF"
        property color bgHoverColor: "#33000000"
        signal clicked()

        width: Math.max(22, Math.round(24 * root.s))
        height: width

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: hMouse.containsMouse ? hBtn.bgHoverColor : "transparent"
            antialiasing: true
        }

        DIcon {
            anchors.centerIn: parent
            name: hBtn.iconName
            size: hBtn.iconSize
            color: hBtn.tintColor
        }

        MouseArea {
            id: hMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: hBtn.clicked()
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad
        fillColor: root.bodyBg

        // Top Apple Notes gold/yellow header band
        Rectangle {
            id: headerBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.headerHeight
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: "#F6C83A" }
                GradientStop { position: 1.0; color: "#E4AE1F" }
            }

            Row {
                id: leftHeader
                anchors.left: parent.left
                anchors.leftMargin: Math.round(10 * root.s)
                anchors.right: rightHeader.left
                anchors.rightMargin: Math.round(6 * root.s)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round(5 * root.s)

                HeaderIconBtn {
                    visible: root.mode === "folder" && root.viewingFolderNote
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "chevron_left"
                    iconSize: Math.max(16, Math.round(19 * root.s))
                    onClicked: root.backToFolderList()
                }

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.showingEditor ? "sticky_note_2" : "folder"
                    size: Math.max(14, Math.round(16 * root.s))
                    filled: true
                    color: "#F5FFFFFF"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(40, leftHeader.width - (root.mode === "folder" && root.viewingFolderNote ? Math.round(52 * root.s) : Math.round(24 * root.s)))
                    text: root.headerTitle
                    color: "#FFFFFF"
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(12, Math.round(14 * root.s))
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            Row {
                id: rightHeader
                anchors.right: parent.right
                anchors.rightMargin: Math.round(8 * root.s)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round(2 * root.s)

                // Subtle saved / unsaved dot indicator when editing
                Rectangle {
                    visible: root.showingEditor
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(5, Math.round(6 * root.s))
                    height: width
                    radius: width / 2
                    color: (root.isDirty || root.isSaving) ? "#FFF3B0" : "#B3FFFFFF"
                    opacity: (root.isDirty || root.isSaving) ? 1.0 : 0.7
                    antialiasing: true
                }

                HeaderIconBtn {
                    visible: root.mode === "folder" && !root.viewingFolderNote
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "refresh"
                    iconSize: Math.max(13, Math.round(15 * root.s))
                    onClicked: root.scanFolder()
                }

                HeaderIconBtn {
                    visible: root.mode === "folder" && root.viewingFolderNote && root.activeFolderFile !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: root.pendingDeletePath === root.activeFolderFile ? "delete_forever" : "delete_outline"
                    iconSize: Math.max(14, Math.round(16 * root.s))
                    tintColor: root.pendingDeletePath === root.activeFolderFile ? "#FF453A" : "#FFFFFF"
                    bgHoverColor: root.pendingDeletePath === root.activeFolderFile ? "#40FF453A" : "#33000000"
                    onClicked: root.requestDeleteNote(root.activeFolderFile)
                }

                HeaderIconBtn {
                    visible: root.mode === "folder"
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "add"
                    iconSize: Math.max(15, Math.round(18 * root.s))
                    onClicked: root.createNewNote()
                }

                HeaderIconBtn {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "open_in_new"
                    iconSize: Math.max(12, Math.round(14 * root.s))
                    onClicked: root.openExternal()
                }
            }
        }

        // 1px warm divider below yellow header
        Rectangle {
            id: warmDivider
            anchors.top: headerBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: root.headerDivider
        }

        // Body container
        Item {
            id: bodyArea
            anchors.top: warmDivider.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            Loader {
                anchors.fill: parent
                sourceComponent: root.showingEditor ? editorView : folderListView
            }
        }
    }

    // Inline Note Editor (Single Note or opened Folder Note)
    Component {
        id: editorView

        Item {
            id: editorRoot
            anchors.fill: parent

            readonly property real padX: Math.round(12 * root.s)
            readonly property real padY: Math.round(10 * root.s)
            readonly property real fontPx: Math.max(11, Math.round(12.5 * root.s))
            readonly property real linePitch: Math.round(fontPx * 1.48)

            Flickable {
                id: editorFlick
                anchors.fill: parent
                anchors.leftMargin: editorRoot.padX
                anchors.rightMargin: editorRoot.padX
                anchors.topMargin: editorRoot.padY
                anchors.bottomMargin: editorRoot.padY
                contentWidth: width
                contentHeight: Math.max(height, noteEditor.implicitHeight + editorRoot.linePitch)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // Optional faint horizontal ruled lines aligned behind text
                Column {
                    visible: root.showRuledLines
                    x: 0
                    y: editorRoot.linePitch - 2
                    width: editorFlick.width
                    spacing: editorRoot.linePitch - 1

                    Repeater {
                        model: Math.max(8, Math.ceil(editorFlick.contentHeight / editorRoot.linePitch) + 2)

                        Rectangle {
                            width: editorFlick.width
                            height: 1
                            color: root.ruledLineColor
                        }
                    }
                }

                TextArea {
                    id: noteEditor
                    width: editorFlick.width
                    height: Math.max(editorFlick.height, implicitHeight)
                    padding: 0
                    topPadding: 0
                    bottomPadding: 0
                    leftPadding: 0
                    rightPadding: 0
                    background: null
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    color: root.textPrimary
                    selectionColor: "#66FFD60A"
                    selectedTextColor: root.textPrimary
                    placeholderText: "Start typing a note…"
                    placeholderTextColor: root.textTertiary
                    font.family: card.tokens.fontText
                    font.pixelSize: editorRoot.fontPx
                    text: root.editorText

                    cursorDelegate: Rectangle {
                        width: Math.max(1.5, 2 * root.s)
                        color: card.tokens.yellow
                        visible: noteEditor.cursorVisible
                    }

                    onTextChanged: {
                        if (root.suppressTextChange)
                            return;
                        if (text === root.editorText)
                            return;
                        root.editorText = text;
                        root.isDirty = true;
                        autosaveTimer.restart();
                    }

                    onActiveFocusChanged: {
                        root.editorHasFocus = activeFocus;
                        if (!activeFocus && root.isDirty)
                            root.saveNow();
                    }

                    Connections {
                        target: root
                        function onEditorTextChanged() {
                            if (noteEditor.text !== root.editorText) {
                                root.suppressTextChange = true;
                                const pos = Math.min(noteEditor.cursorPosition, root.editorText.length);
                                noteEditor.text = root.editorText;
                                noteEditor.cursorPosition = pos;
                                root.suppressTextChange = false;
                            }
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }
            }
        }
    }

    // Folder List View
    Component {
        id: folderListView

        Item {
            anchors.fill: parent

            Text {
                visible: root.folderEntries.length === 0
                anchors.centerIn: parent
                width: parent.width - Math.round(28 * root.s)
                text: "No notes yet.\nTap + to create one."
                color: root.textTertiary
                font.family: card.tokens.fontText
                font.weight: Font.Medium
                font.pixelSize: Math.max(10.5, Math.round(12 * root.s))
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            ListView {
                id: notesList
                visible: root.folderEntries.length > 0
                anchors.fill: parent
                anchors.leftMargin: Math.round(12 * root.s)
                anchors.rightMargin: Math.round(12 * root.s)
                anchors.topMargin: Math.round(4 * root.s)
                anchors.bottomMargin: Math.round(4 * root.s)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.folderEntries

                delegate: Item {
                    id: rowItem
                    required property int index
                    required property var modelData
                    readonly property bool armed: root.pendingDeletePath === modelData.path
                    readonly property bool hovered: rowMouse.containsMouse || deleteMouse.containsMouse
                    width: notesList.width
                    height: Math.max(38, Math.round(44 * root.s))

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: -Math.round(6 * root.s)
                        anchors.rightMargin: -Math.round(6 * root.s)
                        radius: Math.round(8 * root.s)
                        color: rowItem.hovered
                            ? (root.isDark ? "#14FFFFFF" : "#0D000000")
                            : "transparent"
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.pendingDeletePath !== "") {
                                root.pendingDeletePath = "";
                                deleteConfirmTimer.stop();
                            }
                            root.openFolderNote(rowItem.modelData.path);
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: deleteBtn.visible ? deleteBtn.left : parent.right
                        anchors.rightMargin: deleteBtn.visible ? Math.round(6 * root.s) : 0
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.max(1, Math.round(2 * root.s))

                        Text {
                            width: parent.width
                            text: rowItem.modelData.title || "Untitled"
                            color: root.textPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(10.5, Math.round(12 * root.s))
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Row {
                            width: parent.width
                            spacing: Math.round(6 * root.s)

                            Text {
                                id: dateLbl
                                text: root.formatRelativeDate(rowItem.modelData.mtime)
                                color: root.textSecondary
                                font.family: card.tokens.fontText
                                font.weight: Font.Medium
                                font.pixelSize: Math.max(9, Math.round(10.2 * root.s))
                            }

                            Text {
                                width: Math.max(20, parent.width - dateLbl.implicitWidth - parent.spacing)
                                text: rowItem.modelData.snippet || "No additional text"
                                color: root.textTertiary
                                font.family: card.tokens.fontText
                                font.pixelSize: Math.max(9, Math.round(10.2 * root.s))
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }
                    }

                    Rectangle {
                        id: deleteBtn
                        visible: rowItem.hovered || rowItem.armed
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: rowItem.armed ? Math.max(46, Math.round(52 * root.s)) : Math.max(22, Math.round(24 * root.s))
                        height: Math.max(22, Math.round(24 * root.s))
                        radius: height / 2
                        color: rowItem.armed
                            ? card.tokens.red
                            : (deleteMouse.containsMouse ? "#2EFF453A" : "transparent")
                        antialiasing: true

                        Behavior on width {
                            NumberAnimation {
                                duration: 140
                                easing.type: Easing.OutCubic
                            }
                        }

                        Text {
                            visible: rowItem.armed
                            anchors.centerIn: parent
                            text: "Delete"
                            color: "#FFFFFF"
                            font.family: card.tokens.fontText
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(8.5, Math.round(9.5 * root.s))
                        }

                        DIcon {
                            visible: !rowItem.armed
                            anchors.centerIn: parent
                            name: "delete_outline"
                            size: Math.max(13, Math.round(15 * root.s))
                            color: deleteMouse.containsMouse ? card.tokens.red : root.textSecondary
                        }

                        MouseArea {
                            id: deleteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.requestDeleteNote(rowItem.modelData.path)
                        }
                    }

                    Rectangle {
                        visible: rowItem.index < root.folderEntries.length - 1
                        anchors.left: parent.left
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
