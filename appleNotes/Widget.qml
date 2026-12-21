import QtQuick
import Qt.labs.folderlistmodel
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
    readonly property string mode: root.pluginData.mode ?? "note" // "note" | "folder"
    readonly property bool showRuledLines: root.pluginData.showRuledLines ?? false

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
    readonly property real headerHeight: Math.max(Theme.iconSizeLarge, Math.round(Theme.spacingXL * 1.58 * s))

    readonly property color bodyBg: card.tokens.elevatedBg(appearance)
    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color hairline: card.tokens.innerHairline(appearance)
    readonly property color headerTop: Qt.lighter(card.tokens.orange, 1.22)
    readonly property color headerBottom: card.tokens.orange
    readonly property color headerDivider: Theme.withAlpha(Qt.darker(card.tokens.orange, 1.45), 0.35)
    readonly property color headerFg: card.tokens.onOverlayText(1.0)

    property string editorText: ""
    property string lastSavedContent: ""
    property bool isDirty: false
    property bool isSaving: false
    property bool suppressTextChange: false
    property bool editorHasFocus: false
    property string pendingDeletePath: ""
    property var _ensuredDirs: ({})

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

    function ensureDirOnce(dirPath) {
        if (!dirPath || root._ensuredDirs[dirPath])
            return;
        root._ensuredDirs[dirPath] = true;
        Quickshell.execDetached(["mkdir", "-p", dirPath]);
    }

    function ensureParentDirOnce(filePath) {
        const idx = (filePath || "").lastIndexOf("/");
        if (idx > 0)
            ensureDirOnce(filePath.substring(0, idx));
    }

    function ensureStorageReady() {
        ensureDirOnce(root.resolvedFolderPath);
        if (root.mode === "note")
            ensureParentDirOnce(root.resolvedNotePath);
    }

    function formatRelativeDate(fileModified) {
        if (!fileModified)
            return "";
        const d = new Date(fileModified);
        if (isNaN(d.getTime()))
            return "";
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

    // Never spawns mkdir here — directory is ensured once on startup / path change
    function saveNow() {
        if (!root.showingEditor || !root.activeFilePath)
            return;
        autosaveTimer.stop();
        root.isSaving = true;
        root.lastSavedContent = root.editorText;
        root.isDirty = false;
        noteFile.setText(root.editorText);
        saveCooldownTimer.restart();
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
    }

    function createNewNote() {
        ensureDirOnce(root.resolvedFolderPath);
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
        Qt.openUrlExternally(Paths.toFileUrl(target));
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

    // Moves deleted note safely to XDG Trash via DMS built-in CLI (no rm -f)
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
        Quickshell.execDetached([Proc.dmsBin, "trash", "put", filePath]);
    }

    onModeChanged: {
        viewingFolderNote = false;
        ensureStorageReady();
        if (mode === "note")
            noteFile.reload();
    }

    onResolvedNotePathChanged: {
        ensureParentDirOnce(resolvedNotePath);
        if (mode === "note")
            noteFile.reload();
    }

    onResolvedFolderPathChanged: {
        ensureDirOnce(resolvedFolderPath);
    }

    Component.onCompleted: {
        ensureStorageReady();
    }

    Component.onDestruction: {
        if (root.isDirty)
            root.saveNow();
    }

    // Native QML directory watcher (zero python3, zero polling timers)
    FolderListModel {
        id: notesFolderModel
        folder: Paths.toFileUrl(root.resolvedFolderPath)
        nameFilters: ["*.md", "*.txt", "*.MD", "*.TXT"]
        showDirs: false
        showFiles: true
        showDotAndDotDot: false
        sortField: FolderListModel.Time
        sortReversed: false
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
        id: deleteConfirmTimer
        interval: 3000
        repeat: false
        onTriggered: root.pendingDeletePath = ""
    }

    component HeaderIconBtn: Item {
        id: hBtn
        property string iconName: ""
        property real iconSize: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 1.0)
        property color tintColor: root.headerFg
        property color bgHoverColor: card.tokens.overlayScrim(0.20)
        signal clicked()

        width: Math.max(Theme.iconSizeMedium, Math.round(Theme.iconSize * root.s))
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

        Rectangle {
            id: headerBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.headerHeight
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: root.headerTop }
                GradientStop { position: 1.0; color: root.headerBottom }
            }

            Row {
                id: leftHeader
                anchors.left: parent.left
                anchors.leftMargin: card.tokens.space(Theme.spacingM * 0.85, root.s)
                anchors.right: rightHeader.left
                anchors.rightMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                anchors.verticalCenter: parent.verticalCenter
                spacing: card.tokens.space(Theme.spacingXS * 1.25, root.s)

                HeaderIconBtn {
                    visible: root.mode === "folder" && root.viewingFolderNote
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "chevron_left"
                    iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 0.95)
                    onClicked: root.backToFolderList()
                }

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.showingEditor ? "sticky_note_2" : "folder"
                    size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 1.0)
                    filled: true
                    color: card.tokens.onOverlayText(0.95)
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Theme.spacingXL * 1.6, leftHeader.width - (root.mode === "folder" && root.viewingFolderNote ? card.tokens.space(Theme.spacingXL * 2.1, root.s) : card.tokens.space(Theme.spacingXL, root.s)))
                    text: root.headerTitle
                    color: root.headerFg
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightBold
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.0)
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            Row {
                id: rightHeader
                anchors.right: parent.right
                anchors.rightMargin: card.tokens.space(Theme.spacingS, root.s)
                anchors.verticalCenter: parent.verticalCenter
                spacing: card.tokens.space(Theme.spacingXXS, root.s)

                Rectangle {
                    visible: root.showingEditor
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(Theme.spacingXS, Math.round(Theme.spacingS * 0.75 * root.s))
                    height: width
                    radius: width / 2
                    color: (root.isDirty || root.isSaving) ? card.tokens.yellow : card.tokens.onOverlayText(0.70)
                    opacity: (root.isDirty || root.isSaving) ? 1.0 : 0.7
                    antialiasing: true
                }

                HeaderIconBtn {
                    visible: root.mode === "folder" && root.viewingFolderNote && root.activeFolderFile !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: root.pendingDeletePath === root.activeFolderFile ? "delete_forever" : "delete_outline"
                    iconSize: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 1.0)
                    tintColor: root.pendingDeletePath === root.activeFolderFile ? card.tokens.red : root.headerFg
                    bgHoverColor: root.pendingDeletePath === root.activeFolderFile ? Theme.withAlpha(card.tokens.red, 0.25) : card.tokens.overlayScrim(0.20)
                    onClicked: root.requestDeleteNote(root.activeFolderFile)
                }

                HeaderIconBtn {
                    visible: root.mode === "folder"
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "add"
                    iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 0.9)
                    onClicked: root.createNewNote()
                }

                HeaderIconBtn {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "open_in_new"
                    iconSize: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.88)
                    onClicked: root.openExternal()
                }
            }
        }

        Rectangle {
            id: warmDivider
            anchors.top: headerBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.max(1, Math.round(Theme.spacingXXS / 2))
            color: root.headerDivider
        }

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

    // Inline Plain-Text Editor using DMS DTextEdit
    Component {
        id: editorView

        Item {
            id: editorRoot
            anchors.fill: parent

            readonly property real padX: card.tokens.space(Theme.spacingM, root.s)
            readonly property real padY: card.tokens.space(Theme.spacingM * 0.85, root.s)
            readonly property real fontPx: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.04)
            readonly property real linePitch: Math.round(fontPx * 1.48)

            Column {
                visible: root.showRuledLines
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: editorRoot.padX
                anchors.rightMargin: editorRoot.padX
                y: editorRoot.padY + editorRoot.linePitch - 2
                spacing: editorRoot.linePitch - 1

                Repeater {
                    model: Math.max(8, Math.ceil(editorRoot.height / editorRoot.linePitch) + 2)

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: root.hairline
                    }
                }
            }

            DTextEdit {
                id: noteEditor
                anchors.fill: parent
                anchors.leftMargin: editorRoot.padX
                anchors.rightMargin: editorRoot.padX
                anchors.topMargin: editorRoot.padY
                anchors.bottomMargin: editorRoot.padY
                usePopupTransparency: false
                backgroundColor: "transparent"
                borderWidth: 0
                focusedBorderWidth: 0
                topPadding: 0
                bottomPadding: 0
                horizontalPadding: 0
                textColor: root.textPrimary
                placeholderText: "Start typing a note…"
                placeholderColor: root.textTertiary
                font.family: card.tokens.fontText
                font.pixelSize: editorRoot.fontPx
                text: root.editorText

                onTextEdited: {
                    if (root.suppressTextChange)
                        return;
                    if (text === root.editorText)
                        return;
                    root.editorText = text;
                    root.isDirty = true;
                    autosaveTimer.restart();
                }

                onFocusStateChanged: hasFocus => {
                    root.editorHasFocus = hasFocus;
                    if (!hasFocus && root.isDirty)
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
        }
    }

    // Native FolderListModel Note List View
    Component {
        id: folderListView

        Item {
            anchors.fill: parent

            StyledText {
                visible: notesFolderModel.count === 0
                anchors.centerIn: parent
                width: parent.width - card.tokens.space(Theme.spacingXL * 1.15, root.s)
                text: "No notes yet.\nTap + to create one."
                color: root.textTertiary
                font.family: card.tokens.fontText
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            ListView {
                id: notesList
                visible: notesFolderModel.count > 0
                anchors.fill: parent
                anchors.leftMargin: card.tokens.space(Theme.spacingM, root.s)
                anchors.rightMargin: card.tokens.space(Theme.spacingM, root.s)
                anchors.topMargin: card.tokens.space(Theme.spacingXS, root.s)
                anchors.bottomMargin: card.tokens.space(Theme.spacingXS, root.s)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: notesFolderModel

                delegate: Item {
                    id: rowItem
                    required property int index
                    required property string filePath
                    required property string fileName
                    required property date fileModified

                    readonly property bool armed: root.pendingDeletePath === filePath
                    readonly property bool hovered: rowMouse.containsMouse || deleteMouse.containsMouse
                    property string previewTitle: fileName.replace(/\.(md|txt)$/i, "")
                    property string previewSnippet: ""

                    width: notesList.width
                    height: Math.max(Theme.spacingXL * 1.6, Math.round(Theme.spacingXL * 1.84 * root.s))

                    FileView {
                        id: previewFv
                        path: rowItem.filePath
                        printErrors: false
                        onLoaded: {
                            const raw = text() || "";
                            const lines = raw.split(/\r?\n/).map(l => l.trim()).filter(l => l.length > 0);
                            if (lines.length > 0) {
                                rowItem.previewTitle = lines[0].replace(/^#+\s*/, "").trim() || rowItem.fileName.replace(/\.(md|txt)$/i, "");
                                rowItem.previewSnippet = lines.length > 1 ? lines[1].replace(/^#+\s*/, "").trim() : "";
                            } else {
                                rowItem.previewTitle = rowItem.fileName.replace(/\.(md|txt)$/i, "");
                                rowItem.previewSnippet = "";
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: -card.tokens.space(Theme.spacingS * 0.75, root.s)
                        anchors.rightMargin: -card.tokens.space(Theme.spacingS * 0.75, root.s)
                        radius: Math.round(Theme.cornerRadiusS * root.s)
                        color: rowItem.hovered ? card.tokens.subtleFill(root.appearance, 0.08) : "transparent"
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
                            root.openFolderNote(rowItem.filePath);
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: deleteBtn.visible ? deleteBtn.left : parent.right
                        anchors.rightMargin: deleteBtn.visible ? card.tokens.space(Theme.spacingS * 0.75, root.s) : 0
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                        StyledText {
                            width: parent.width
                            text: rowItem.previewTitle || "Untitled"
                            color: root.textPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Row {
                            width: parent.width
                            spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                            StyledText {
                                id: dateLbl
                                text: root.formatRelativeDate(rowItem.fileModified)
                                color: root.textSecondary
                                font.family: card.tokens.fontText
                                font.weight: Theme.fontWeightMedium
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.02)
                                wrapMode: Text.NoWrap
                            }

                            StyledText {
                                width: Math.max(Theme.spacingL, parent.width - dateLbl.implicitWidth - parent.spacing)
                                text: rowItem.previewSnippet || "No additional text"
                                color: root.textTertiary
                                font.family: card.tokens.fontText
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.02)
                                wrapMode: Text.NoWrap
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
                        width: rowItem.armed ? Math.max(Theme.spacingXL * 2, Math.round(Theme.spacingXL * 2.16 * root.s)) : Math.max(Theme.iconSizeMedium, Math.round(Theme.iconSize * root.s))
                        height: Math.max(Theme.iconSizeMedium, Math.round(Theme.iconSize * root.s))
                        radius: height / 2
                        color: rowItem.armed
                            ? card.tokens.red
                            : (deleteMouse.containsMouse ? Theme.withAlpha(card.tokens.red, 0.18) : "transparent")
                        antialiasing: true

                        Behavior on width {
                            NumberAnimation {
                                duration: 140
                                easing.type: Easing.OutCubic
                            }
                        }

                        StyledText {
                            visible: rowItem.armed
                            anchors.centerIn: parent
                            text: "Trash"
                            color: card.tokens.onOverlayText(1.0)
                            font.family: card.tokens.fontText
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.95)
                            wrapMode: Text.NoWrap
                        }

                        DIcon {
                            visible: !rowItem.armed
                            anchors.centerIn: parent
                            name: "delete_outline"
                            size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.94)
                            color: deleteMouse.containsMouse ? card.tokens.red : root.textSecondary
                        }

                        MouseArea {
                            id: deleteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.requestDeleteNote(rowItem.filePath)
                        }
                    }

                    Rectangle {
                        visible: rowItem.index < notesFolderModel.count - 1
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: root.hairline
                    }
                }

                DScrollbar {
                    targetFlickable: notesList
                }
            }
        }
    }
}
