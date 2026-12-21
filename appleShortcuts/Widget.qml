import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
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

    readonly property string appearance: root.pluginData.appearance ?? "dark"
    readonly property string layoutMode: root.pluginData.layout ?? "auto" // "auto" | "single" | "stack2" | "grid4" | "grid8"
    readonly property bool smallGrid2x2: root.pluginData.smallGrid2x2 ?? false
    readonly property string groupFilter: (root.pluginData.groupFilter ?? "").trim().toLowerCase()
    readonly property string defaultConfigPath: Paths.strip(Paths.config) + "/apple-shortcuts.json"
    readonly property string configuredPath: (root.pluginData.configPath ?? "").trim()
    readonly property string resolvedConfigPath: Paths.expandTilde(configuredPath || defaultConfigPath)

    readonly property string effectiveLayout: {
        if (layoutMode !== "auto")
            return layoutMode;
        if (width < 220 && height < 220 && filteredShortcuts.length === 1)
            return "single";
        if (width >= 260 && height >= 260)
            return "grid8";
        if (width >= height * 1.45 && height < 260)
            return "grid4";
        return "stack2";
    }

    readonly property int gridCols: {
        switch (effectiveLayout) {
        case "single":
            return 1;
        case "stack2":
            return smallGrid2x2 ? 2 : 1;
        default:
            return 2;
        }
    }

    readonly property int gridRows: {
        switch (effectiveLayout) {
        case "single":
            return 1;
        case "grid8":
            return 4;
        default:
            return 2;
        }
    }

    readonly property int maxTiles: gridCols * gridRows
    readonly property bool isWide: width >= height * 1.45
    readonly property real s: isWide
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((isWide ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)
    readonly property real innerPad: effectiveLayout === "single" ? 0 : Math.round(11 * s)
    readonly property real tileGap: Math.round(9 * s)

    readonly property var starterShortcuts: [
        {
            "id": "screenshot",
            "title": "Screenshot",
            "color": "blue",
            "icon": "screenshot_monitor",
            "command": ["dms", "screenshot"],
            "detached": true
        },
        {
            "id": "toggle-mute",
            "title": "Toggle Mute",
            "color": "pink",
            "icon": "volume_off",
            "command": ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"],
            "detached": false
        },
        {
            "id": "lock-screen",
            "title": "Lock Screen",
            "color": "indigo",
            "icon": "lock",
            "command": ["dms", "ipc", "call", "lock", "lock"],
            "detached": true
        },
        {
            "id": "reload-dms",
            "title": "Reload DMS",
            "color": "orange",
            "icon": "refresh",
            "command": ["dms", "restart"],
            "detached": true
        }
    ]

    property var allShortcuts: []
    property var tileStates: ({})      // { [id]: "running" | "ok" | "err" }
    property var stateDeadlines: ({})  // { [id]: epochMs }
    property var _usedProcIds: ({})
    property bool isSeeding: false

    readonly property var filteredShortcuts: {
        const list = allShortcuts || [];
        if (groupFilter === "")
            return list;
        return list.filter(item => String(item.group || "").trim().toLowerCase() === groupFilter);
    }

    readonly property var visibleShortcuts: filteredShortcuts.slice(0, maxTiles)

    function ensureParentDir(filePath) {
        const idx = (filePath || "").lastIndexOf("/");
        if (idx > 0)
            Quickshell.execDetached(["mkdir", "-p", filePath.substring(0, idx)]);
    }

    function gradientForColor(nameOrHex) {
        const key = String(nameOrHex || "blue").trim().toLowerCase();
        switch (key) {
        case "blue":
            return ["#1A8CFF", "#0066D6"];
        case "indigo":
            return ["#6D6BF0", "#4946C8"];
        case "purple":
            return ["#C864FA", "#9E3FD1"];
        case "pink":
            return ["#FF456D", "#D9234B"];
        case "red":
            return ["#FF5449", "#D93026"];
        case "orange":
            return ["#FFA81A", "#DE8200"];
        case "green":
            return ["#38D962", "#22AD46"];
        case "teal":
            return ["#4AD2EA", "#26A4BC"];
        case "slate":
            return ["#6E6E73", "#48484A"];
        default:
            if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(key)) {
                const c = Qt.color(key);
                return [Qt.lighter(c, 1.12), Qt.darker(c, 1.14)];
            }
            return ["#1A8CFF", "#0066D6"];
        }
    }

    function setTileState(id, state, clearAfterMs) {
        const nextStates = Object.assign({}, root.tileStates);
        const nextDeadlines = Object.assign({}, root.stateDeadlines);
        if (!state) {
            delete nextStates[id];
            delete nextDeadlines[id];
        } else {
            nextStates[id] = state;
            if (clearAfterMs > 0)
                nextDeadlines[id] = Date.now() + clearAfterMs;
            else
                delete nextDeadlines[id];
        }
        root.tileStates = nextStates;
        root.stateDeadlines = nextDeadlines;
    }

    function normalizeArgv(cmd) {
        if (cmd === null || cmd === undefined)
            return [];
        if (typeof cmd === "string") {
            const trimmed = cmd.trim();
            return trimmed.length > 0 ? ["sh", "-c", trimmed] : [];
        }
        // Qt6 QML converts JS arrays inside `property var` objects into list wrappers where Array.isArray() is false
        if (typeof cmd === "object" && typeof cmd.length === "number") {
            const out = [];
            for (let i = 0; i < cmd.length; i++) {
                const part = String(cmd[i] ?? "");
                if (part.length > 0)
                    out.push(part);
            }
            return out;
        }
        return [];
    }

    function runShortcut(item) {
        if (!item || !item.id)
            return;
        const argv = normalizeArgv(item.command);
        if (argv.length === 0) {
            setTileState(item.id, "err", 900);
            return;
        }
        if (item.detached === true) {
            Quickshell.execDetached(argv);
            setTileState(item.id, "ok", 500);
            return;
        }
        const procId = "appleShortcuts-" + (root.instanceId || "default") + "-" + item.id;
        root._usedProcIds[procId] = true;
        setTileState(item.id, "running", 0);
        Proc.runCommand(procId, argv, (out, code, timedOut) => {
            if (!timedOut && code === 0) {
                root.setTileState(item.id, "ok", 900);
            } else {
                root.setTileState(item.id, "err", 900);
            }
        }, 0, 15000, root);
    }

    function parseShortcuts(raw) {
        try {
            if (!raw || !raw.trim()) {
                root.allShortcuts = [];
                return;
            }
            const parsed = JSON.parse(raw);
            if (!Array.isArray(parsed)) {
                root.allShortcuts = [];
                return;
            }
            root.allShortcuts = parsed.map((item, idx) => ({
                id: item.id !== undefined ? String(item.id) : ("sc-" + idx),
                title: String(item.title || "Shortcut"),
                color: String(item.color || "blue"),
                icon: String(item.icon || "bolt"),
                command: item.command,
                detached: item.detached === true,
                group: item.group ? String(item.group) : ""
            }));
        } catch (e) {
            root.allShortcuts = [];
        }
    }

    function seedStarterFile() {
        if (root.isSeeding)
            return;
        root.isSeeding = true;
        ensureParentDir(root.resolvedConfigPath);
        const content = JSON.stringify(root.starterShortcuts, null, 2);
        root.allShortcuts = root.starterShortcuts.slice();
        configFile.setText(content);
        seedCooldownTimer.restart();
    }

    onResolvedConfigPathChanged: {
        ensureParentDir(resolvedConfigPath);
        configFile.reload();
    }

    Component.onCompleted: {
        ensureParentDir(resolvedConfigPath);
    }

    Component.onDestruction: {
        for (const id in root._usedProcIds)
            Proc.release(id);
        root._usedProcIds = {};
    }

    FileView {
        id: configFile
        path: root.resolvedConfigPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (root.isSeeding)
                return;
            root.parseShortcuts(text());
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) {
                root.seedStarterFile();
            }
        }
        onSaved: seedCooldownTimer.restart()
        onSaveFailed: root.isSeeding = false
        onFileChanged: {
            if (!root.isSeeding && !seedCooldownTimer.running)
                reload();
        }
    }

    Timer {
        id: seedCooldownTimer
        interval: 350
        repeat: false
        onTriggered: root.isSeeding = false
    }

    Timer {
        id: stateClearTimer
        interval: 100
        repeat: true
        running: Object.keys(root.stateDeadlines).length > 0
        onTriggered: {
            const now = Date.now();
            const deadlines = root.stateDeadlines;
            const nextDeadlines = {};
            const nextStates = Object.assign({}, root.tileStates);
            let changed = false;
            for (const id in deadlines) {
                if (now >= deadlines[id]) {
                    delete nextStates[id];
                    changed = true;
                } else {
                    nextDeadlines[id] = deadlines[id];
                }
            }
            if (changed) {
                root.tileStates = nextStates;
                root.stateDeadlines = nextDeadlines;
            }
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

        // Empty state
        Column {
            visible: root.visibleShortcuts.length === 0
            anchors.centerIn: parent
            width: parent.width - Math.round(28 * root.s)
            spacing: Math.round(6 * root.s)

            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "bolt"
                size: Math.max(26, Math.round(36 * root.s))
                color: card.tokens.textTertiary(root.appearance)
            }

            Text {
                width: parent.width
                text: root.groupFilter !== ""
                    ? ("No shortcuts in \"" + root.groupFilter + "\"")
                    : "No shortcuts configured"
                color: card.tokens.textSecondary(root.appearance)
                font.family: card.tokens.fontText
                font.weight: Font.Medium
                font.pixelSize: Math.max(9.5, Math.round(11 * root.s))
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

        // Responsive Shortcuts tile grid
        Grid {
            id: tileGrid
            visible: root.visibleShortcuts.length > 0
            anchors.fill: parent
            anchors.margins: root.innerPad
            columns: root.gridCols
            rows: root.gridRows
            spacing: root.effectiveLayout === "single" ? 0 : root.tileGap

            readonly property real tileW: Math.floor((width - spacing * Math.max(0, columns - 1)) / Math.max(1, columns))
            readonly property real tileH: Math.floor((height - spacing * Math.max(0, rows - 1)) / Math.max(1, rows))

            Repeater {
                model: root.visibleShortcuts

                Item {
                    id: tile
                    required property var modelData
                    readonly property var colors: root.gradientForColor(modelData.color)
                    readonly property string state: root.tileStates[modelData.id] || ""
                    readonly property bool isSingle: root.effectiveLayout === "single"
                    readonly property real tileRadius: isSingle ? root.cardRad : Math.max(10, Math.round(14 * root.s))
                    readonly property bool isCompact: height < 58 || width < 100

                    width: tileGrid.tileW
                    height: tileGrid.tileH
                    scale: tileMouse.pressed ? 0.96 : 1.0

                    Behavior on scale {
                        NumberAnimation {
                            duration: 100
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: tile.tileRadius
                        antialiasing: true
                        border.width: tile.isSingle ? 0 : 1
                        border.color: "#29FFFFFF"
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: tile.colors[0] }
                            GradientStop { position: 1.0; color: tile.colors[1] }
                        }
                    }

                    // Subtle hover sheen
                    Rectangle {
                        anchors.fill: parent
                        radius: tile.tileRadius
                        color: "#14FFFFFF"
                        opacity: tileMouse.containsMouse ? 1.0 : 0.0
                        antialiasing: true

                        Behavior on opacity {
                            NumberAnimation { duration: 120 }
                        }
                    }

                    // Top-left Material icon
                    DIcon {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: Math.round((tile.isSingle ? 16 : 11) * root.s)
                        anchors.topMargin: Math.round((tile.isSingle ? 16 : 9) * root.s)
                        name: tile.modelData.icon || "bolt"
                        size: tile.isSingle
                            ? Math.max(28, Math.round(36 * root.s))
                            : (tile.isCompact ? Math.max(14, Math.round(17 * root.s)) : Math.max(16, Math.round(21 * root.s)))
                        filled: true
                        color: "#FFFFFF"
                    }

                    // Top-right status badge (running / ok / err)
                    Item {
                        visible: tile.state !== ""
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: Math.round((tile.isSingle ? 14 : 9) * root.s)
                        anchors.topMargin: Math.round((tile.isSingle ? 14 : 8) * root.s)
                        width: Math.max(16, Math.round(18 * root.s))
                        height: width

                        // Running pulse ring
                        Rectangle {
                            id: runPulse
                            visible: tile.state === "running"
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.72)
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: 2
                            border.color: "#E6FFFFFF"
                            antialiasing: true

                            SequentialAnimation on opacity {
                                running: tile.state === "running"
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.3; duration: 420; easing.type: Easing.InOutQuad }
                                NumberAnimation { to: 1.0; duration: 420; easing.type: Easing.InOutQuad }
                            }
                        }

                        // Success / Error badge
                        Rectangle {
                            visible: tile.state === "ok" || tile.state === "err"
                            anchors.fill: parent
                            radius: width / 2
                            color: tile.state === "err" ? "#D9FF453A" : "#40000000"
                            antialiasing: true

                            DIcon {
                                anchors.centerIn: parent
                                name: tile.state === "err" ? "priority_high" : "check"
                                size: Math.max(11, Math.round(13 * root.s))
                                filled: true
                                color: "#FFFFFF"
                            }
                        }
                    }

                    // Bottom-left bold title (max 2 lines)
                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: Math.round((tile.isSingle ? 16 : 11) * root.s)
                        anchors.rightMargin: Math.round((tile.isSingle ? 16 : 11) * root.s)
                        anchors.bottomMargin: Math.round((tile.isSingle ? 14 : 9) * root.s)
                        text: tile.modelData.title
                        color: "#FFFFFF"
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.Bold
                        font.pixelSize: tile.isSingle
                            ? Math.max(14, Math.round(17 * root.s))
                            : (tile.isCompact ? Math.max(10, Math.round(11.5 * root.s)) : Math.max(11, Math.round(12.8 * root.s)))
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        lineHeight: 1.08
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runShortcut(tile.modelData)
                    }
                }
            }
        }
    }
}
