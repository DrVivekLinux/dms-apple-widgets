import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: Math.round(Theme.spacingXL * 14.2)
    property real defaultHeight: Math.round(Theme.spacingXL * 7.1)
    minWidth: Math.round(Theme.spacingXL * 6.2)
    minHeight: Math.round(Theme.spacingXL * 6.2)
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
        if (width < Theme.spacingXL * 9.2 && height < Theme.spacingXL * 9.2 && filteredShortcuts.length === 1)
            return "single";
        if (width >= Theme.spacingXL * 10.8 && height >= Theme.spacingXL * 10.8)
            return "grid8";
        if (width >= height * 1.45 && height < Theme.spacingXL * 10.8)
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
    readonly property real innerPad: effectiveLayout === "single" ? 0 : card.tokens.space(Theme.spacingM * 0.92, s)
    readonly property real tileGap: card.tokens.space(Theme.spacingS * 1.12, s)

    // 100% compositor-agnostic starter shortcuts using DMS built-in CLI/IPC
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
            "command": ["dms", "ipc", "call", "audio", "mute"],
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
    property var tileStates: ({})
    property var stateDeadlines: ({})
    property var _usedProcIds: ({})
    property var _ensuredDirs: ({})
    property bool isSeeding: false

    readonly property var filteredShortcuts: {
        const list = allShortcuts || [];
        if (groupFilter === "")
            return list;
        return list.filter(item => String(item.group || "").trim().toLowerCase() === groupFilter);
    }

    readonly property var visibleShortcuts: filteredShortcuts.slice(0, maxTiles)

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

    // Tile gradients derived dynamically from DMS Theme semantic hues (zero hardcoded hex)
    function gradientForColor(nameOrHex) {
        const key = String(nameOrHex || "blue").trim().toLowerCase();
        let base;
        switch (key) {
        case "blue":
            base = Theme.info;
            break;
        case "indigo":
            base = Qt.darker(Theme.primary, 1.05);
            break;
        case "purple":
            base = Theme.tertiary;
            break;
        case "pink":
            base = Theme.error;
            break;
        case "red":
            base = Qt.darker(Theme.error, 1.08);
            break;
        case "orange":
            base = Theme.warning;
            break;
        case "green":
            base = Theme.success;
            break;
        case "teal":
            base = Theme.secondary;
            break;
        case "slate":
            base = Theme.outline;
            break;
        default:
            base = /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(key) ? Qt.color(key) : Theme.info;
            break;
        }
        return [Qt.lighter(base, 1.12), Qt.darker(base, 1.18)];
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
            if (!timedOut && code === 0)
                root.setTileState(item.id, "ok", 900);
            else
                root.setTileState(item.id, "err", 900);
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
        ensureParentDirOnce(root.resolvedConfigPath);
        const content = JSON.stringify(root.starterShortcuts, null, 2);
        root.allShortcuts = root.starterShortcuts.slice();
        configFile.setText(content);
        seedCooldownTimer.restart();
    }

    onResolvedConfigPathChanged: {
        ensureParentDirOnce(resolvedConfigPath);
        configFile.reload();
    }

    Component.onCompleted: {
        ensureParentDirOnce(resolvedConfigPath);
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
            if (err === FileViewError.FileNotFound)
                root.seedStarterFile();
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

        Column {
            visible: root.visibleShortcuts.length === 0
            anchors.centerIn: parent
            width: parent.width - card.tokens.space(Theme.spacingXL * 1.15, root.s)
            spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "bolt"
                size: card.tokens.iconPx(Theme.iconSizeLarge, root.s, 1.12)
                color: card.tokens.textTertiary(root.appearance)
            }

            StyledText {
                width: parent.width
                text: root.groupFilter !== ""
                    ? ("No shortcuts in \"" + root.groupFilter + "\"")
                    : "No shortcuts configured"
                color: card.tokens.textSecondary(root.appearance)
                font.family: card.tokens.fontText
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.1)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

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
                    readonly property real tileRadius: isSingle ? root.cardRad : Math.max(Theme.cornerRadiusS, Math.round(Theme.cornerRadiusL * root.s))
                    readonly property bool isCompact: height < Theme.spacingXL * 2.4 || width < Theme.spacingXL * 4.2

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
                        border.width: tile.isSingle ? 0 : Math.max(1, Math.round(Theme.spacingXXS / 2))
                        border.color: card.tokens.onOverlayText(0.16)
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: tile.colors[0] }
                            GradientStop { position: 1.0; color: tile.colors[1] }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: tile.tileRadius
                        color: card.tokens.onOverlayText(0.08)
                        opacity: tileMouse.containsMouse ? 1.0 : 0.0
                        antialiasing: true

                        Behavior on opacity {
                            NumberAnimation { duration: 120 }
                        }
                    }

                    DIcon {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: card.tokens.space(tile.isSingle ? Theme.spacingL : Theme.spacingM * 0.92, root.s)
                        anchors.topMargin: card.tokens.space(tile.isSingle ? Theme.spacingL : Theme.spacingS * 1.12, root.s)
                        name: tile.modelData.icon || "bolt"
                        size: tile.isSingle
                            ? card.tokens.iconPx(Theme.iconSizeLarge, root.s, 1.12)
                            : (tile.isCompact ? card.tokens.iconPx(Theme.iconSizeSmall, root.s, 1.06) : card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.05))
                        filled: true
                        color: card.tokens.onOverlayText(1.0)
                    }

                    Item {
                        visible: tile.state !== ""
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: card.tokens.space(tile.isSingle ? Theme.spacingM * 1.15 : Theme.spacingS * 1.12, root.s)
                        anchors.topMargin: card.tokens.space(tile.isSingle ? Theme.spacingM * 1.15 : Theme.spacingS, root.s)
                        width: Math.max(Theme.iconSizeSmall, Math.round(Theme.iconSizeMedium * 0.9 * root.s))
                        height: width

                        Rectangle {
                            visible: tile.state === "running"
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.72)
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: Math.max(Theme.outlineWidth * 1.5, Theme.spacingXXS)
                            border.color: card.tokens.onOverlayText(0.90)
                            antialiasing: true

                            SequentialAnimation on opacity {
                                running: tile.state === "running"
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.3; duration: 420; easing.type: Easing.InOutQuad }
                                NumberAnimation { to: 1.0; duration: 420; easing.type: Easing.InOutQuad }
                            }
                        }

                        Rectangle {
                            visible: tile.state === "ok" || tile.state === "err"
                            anchors.fill: parent
                            radius: width / 2
                            color: tile.state === "err" ? Theme.withAlpha(card.tokens.red, 0.85) : card.tokens.overlayScrim(0.28)
                            antialiasing: true

                            DIcon {
                                anchors.centerIn: parent
                                name: tile.state === "err" ? "priority_high" : "check"
                                size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.8)
                                filled: true
                                color: card.tokens.onOverlayText(1.0)
                            }
                        }
                    }

                    StyledText {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: card.tokens.space(tile.isSingle ? Theme.spacingL : Theme.spacingM * 0.92, root.s)
                        anchors.rightMargin: card.tokens.space(tile.isSingle ? Theme.spacingL : Theme.spacingM * 0.92, root.s)
                        anchors.bottomMargin: card.tokens.space(tile.isSingle ? Theme.spacingM * 1.15 : Theme.spacingS * 1.12, root.s)
                        text: tile.modelData.title
                        color: card.tokens.onOverlayText(1.0)
                        font.family: card.tokens.fontDisplay
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: tile.isSingle
                            ? card.tokens.fontPx(Theme.fontSizeLarge, root.s, 1.06)
                            : (tile.isCompact ? card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.96) : card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.06))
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
