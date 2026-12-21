import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets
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
    readonly property string mode: root.pluginData.mode ?? "folder" // "folder" | "single"
    readonly property string configuredFolder: (root.pluginData.folderPath ?? "").trim()
    readonly property string configuredImage: (root.pluginData.imagePath ?? "").trim()
    readonly property string resolvedFolderPath: Paths.expandTilde(configuredFolder || "~/Pictures")
    readonly property string resolvedImagePath: configuredImage ? Paths.expandTilde(configuredImage) : ""
    readonly property int intervalMinutes: {
        const parsed = parseInt(root.pluginData.intervalMinutes ?? "15", 10);
        return isNaN(parsed) || parsed < 0 ? 15 : parsed;
    }
    readonly property bool shuffle: root.pluginData.shuffle ?? true
    readonly property bool showCaption: root.pluginData.showCaption ?? true
    readonly property string customTitle: (root.pluginData.customTitle ?? "").trim()

    readonly property bool isWide: width >= height * 1.45
    readonly property real s: isWide
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.9))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((isWide ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)

    readonly property string _scanProcId: "applePhotos-scan-" + (root.instanceId || "default")

    property var photoList: []
    property int currentIndex: 0
    property string currentPath: ""
    property bool showBufferA: true
    property string urlA: ""
    property string urlB: ""
    property string pendingUrl: ""
    property bool hasDisplayedImage: false

    readonly property bool hasPhoto: currentPath !== "" && hasDisplayedImage
    readonly property string folderDisplayName: {
        const trimmed = (resolvedFolderPath || "").replace(/\/+$/, "");
        const idx = trimmed.lastIndexOf("/");
        return idx >= 0 ? trimmed.substring(idx + 1) : trimmed;
    }
    readonly property string captionTitle: {
        if (customTitle !== "")
            return customTitle;
        if (!currentPath)
            return "";
        const base = currentPath.split("/").pop() || "";
        const noExt = base.replace(/\.[^.]+$/, "");
        const cleaned = noExt.replace(/[_-]+/g, " ").replace(/\s+/g, " ").trim();
        return cleaned || folderDisplayName || "Featured Photo";
    }
    readonly property string captionSubtitle: {
        if (!currentPath)
            return "";
        if (mode === "single")
            return "Featured Photo";
        if (photoList.length > 0)
            return folderDisplayName + " · " + (currentIndex + 1) + " / " + photoList.length;
        return folderDisplayName;
    }

    function shuffleArray(arr) {
        const out = arr.slice();
        for (let i = out.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            const tmp = out[i];
            out[i] = out[j];
            out[j] = tmp;
        }
        return out;
    }

    function showPath(filePath) {
        if (!filePath) {
            currentPath = "";
            pendingUrl = "";
            hasDisplayedImage = false;
            urlA = "";
            urlB = "";
            return;
        }
        const fileUrl = Paths.toFileUrl(filePath);
        if (filePath === currentPath && hasDisplayedImage)
            return;
        currentPath = filePath;
        pendingUrl = fileUrl;

        if (!hasDisplayedImage) {
            showBufferA = true;
            urlA = fileUrl;
            return;
        }

        // Load next photo into the hidden buffer so crossfade runs only when Ready
        if (showBufferA) {
            if (urlB === fileUrl) {
                showBufferA = false;
                pendingUrl = "";
            } else {
                urlB = fileUrl;
            }
        } else {
            if (urlA === fileUrl) {
                showBufferA = true;
                pendingUrl = "";
            } else {
                urlA = fileUrl;
            }
        }
    }

    function stepPhoto(delta) {
        if (mode !== "folder" || photoList.length === 0)
            return;
        const len = photoList.length;
        const nextIdx = ((currentIndex + delta) % len + len) % len;
        currentIndex = nextIdx;
        showPath(photoList[nextIdx]);
        if (rotationTimer.running)
            rotationTimer.restart();
    }

    function scanFolder() {
        if (mode !== "folder")
            return;
        Proc.runCommand(
            root._scanProcId,
            [
                "find", root.resolvedFolderPath,
                "-maxdepth", "2",
                "-type", "f",
                "(",
                "-iname", "*.jpg",
                "-o", "-iname", "*.jpeg",
                "-o", "-iname", "*.png",
                "-o", "-iname", "*.webp",
                "-o", "-iname", "*.avif",
                ")"
            ],
            (out, code) => {
                if (code !== 0 || !out) {
                    root.photoList = [];
                    root.showPath("");
                    return;
                }
                const files = out
                    .split(/\r?\n/)
                    .map(l => l.trim())
                    .filter(l => l.length > 0);
                if (files.length === 0) {
                    root.photoList = [];
                    root.showPath("");
                    return;
                }
                files.sort();
                const ordered = root.shuffle ? root.shuffleArray(files) : files;
                root.photoList = ordered;
                root.currentIndex = 0;
                root.showPath(ordered[0]);
            },
            50,
            8000,
            root
        );
    }

    function reloadSource() {
        if (mode === "single") {
            photoList = resolvedImagePath ? [resolvedImagePath] : [];
            currentIndex = 0;
            showPath(resolvedImagePath);
        } else {
            scanFolder();
        }
    }

    function openCurrentPhoto() {
        if (!currentPath)
            return;
        Quickshell.execDetached(["xdg-open", currentPath]);
    }

    onModeChanged: reloadSource()
    onResolvedFolderPathChanged: {
        if (mode === "folder")
            scanFolder();
    }
    onResolvedImagePathChanged: {
        if (mode === "single")
            reloadSource();
    }
    onShuffleChanged: {
        if (mode === "folder" && photoList.length > 1) {
            const cur = currentPath;
            if (shuffle) {
                const rest = photoList.filter(p => p !== cur);
                photoList = [cur].concat(shuffleArray(rest));
                currentIndex = 0;
            } else {
                const sorted = photoList.slice().sort();
                photoList = sorted;
                const idx = sorted.indexOf(cur);
                currentIndex = idx >= 0 ? idx : 0;
            }
        }
    }

    Component.onCompleted: reloadSource()
    Component.onDestruction: Proc.release(root._scanProcId)

    Timer {
        id: rotationTimer
        interval: Math.max(1, root.intervalMinutes) * 60000
        repeat: true
        running: root.mode === "folder" && root.intervalMinutes > 0 && root.photoList.length > 1
        onTriggered: root.stepPhoto(1)
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

        // Dual-buffer Image crossfade
        Image {
            id: imgA
            anchors.fill: parent
            source: root.urlA
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(Math.max(1, Math.round(width * 2)), Math.max(1, Math.round(height * 2)))
            opacity: (root.hasDisplayedImage && root.showBufferA) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 450
                    easing.type: Easing.InOutQuad
                }
            }

            onStatusChanged: {
                if (status === Image.Ready && source.toString() === root.pendingUrl) {
                    root.hasDisplayedImage = true;
                    root.showBufferA = true;
                    root.pendingUrl = "";
                } else if (status === Image.Error && source.toString() === root.pendingUrl) {
                    root.pendingUrl = "";
                    if (root.mode === "folder" && root.photoList.length > 1)
                        Qt.callLater(() => root.stepPhoto(1));
                }
            }
        }

        Image {
            id: imgB
            anchors.fill: parent
            source: root.urlB
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(Math.max(1, Math.round(width * 2)), Math.max(1, Math.round(height * 2)))
            opacity: (root.hasDisplayedImage && !root.showBufferA) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: 450
                    easing.type: Easing.InOutQuad
                }
            }

            onStatusChanged: {
                if (status === Image.Ready && source.toString() === root.pendingUrl) {
                    root.hasDisplayedImage = true;
                    root.showBufferA = false;
                    root.pendingUrl = "";
                } else if (status === Image.Error && source.toString() === root.pendingUrl) {
                    root.pendingUrl = "";
                    if (root.mode === "folder" && root.photoList.length > 1)
                        Qt.callLater(() => root.stepPhoto(1));
                }
            }
        }

        // Empty state
        Column {
            visible: !root.hasPhoto
            anchors.centerIn: parent
            width: parent.width - Math.round(28 * root.s)
            spacing: Math.round(6 * root.s)

            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "photo_library"
                size: Math.max(26, Math.round(36 * root.s))
                color: card.tokens.textTertiary(root.appearance)
            }

            Text {
                width: parent.width
                text: root.mode === "single"
                    ? "Set a photo path in Settings"
                    : "Select a folder in Settings"
                color: card.tokens.textSecondary(root.appearance)
                font.family: card.tokens.fontText
                font.weight: Font.Medium
                font.pixelSize: Math.max(9.5, Math.round(11 * root.s))
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

        // Featured Photos bottom gradient scrim
        Rectangle {
            visible: root.hasPhoto && root.showCaption
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.round(parent.height * 0.38)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 1.0; color: "#A6000000" }
            }
        }

        // Bottom-left caption
        Column {
            visible: root.hasPhoto && root.showCaption
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Math.round(12 * root.s)
            spacing: 1

            Text {
                width: parent.width
                text: root.captionTitle
                color: "#FFFFFF"
                font.family: card.tokens.fontDisplay
                font.weight: Font.Bold
                font.pixelSize: Math.max(11, Math.round(13.5 * root.s))
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                visible: root.captionSubtitle !== ""
                width: parent.width
                text: root.captionSubtitle
                color: "#C7FFFFFF"
                font.family: card.tokens.fontText
                font.pixelSize: Math.max(8.5, Math.round(10 * root.s))
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        // Double-click to open current photo externally + hover tracking
        MouseArea {
            id: surfaceMouse
            anchors.fill: parent
            hoverEnabled: true
            onDoubleClicked: root.openCurrentPhoto()
        }

        // Hover prev/next controls (folder mode with >1 photo)
        component NavChevron: Item {
            id: nav
            property string iconName: ""
            signal clicked()

            width: Math.max(22, Math.round(26 * root.s))
            height: width
            opacity: (surfaceMouse.containsMouse || navMouse.containsMouse) ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: navMouse.containsMouse ? "#99000000" : "#66000000"
                border.width: 1
                border.color: "#26FFFFFF"
                antialiasing: true
            }

            DIcon {
                anchors.centerIn: parent
                name: nav.iconName
                size: Math.max(14, Math.round(17 * root.s))
                color: "#FFFFFF"
            }

            MouseArea {
                id: navMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: nav.clicked()
            }
        }

        NavChevron {
            visible: root.mode === "folder" && root.photoList.length > 1
            anchors.left: parent.left
            anchors.leftMargin: Math.round(8 * root.s)
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron_left"
            onClicked: root.stepPhoto(-1)
        }

        NavChevron {
            visible: root.mode === "folder" && root.photoList.length > 1
            anchors.right: parent.right
            anchors.rightMargin: Math.round(8 * root.s)
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron_right"
            onClicked: root.stepPhoto(1)
        }
    }
}
