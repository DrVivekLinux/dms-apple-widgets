import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import qs.Common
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

    function syncFromFolderModel() {
        if (mode !== "folder")
            return;
        const files = [];
        for (let i = 0; i < photosFolderModel.count; i++) {
            const p = photosFolderModel.get(i, "filePath");
            if (p)
                files.push(String(p));
        }
        if (files.length === 0) {
            root.photoList = [];
            root.showPath("");
            return;
        }
        files.sort();
        const ordered = root.shuffle ? root.shuffleArray(files) : files;
        root.photoList = ordered;
        const existingIdx = ordered.indexOf(root.currentPath);
        if (existingIdx >= 0) {
            root.currentIndex = existingIdx;
        } else {
            root.currentIndex = 0;
            root.showPath(ordered[0]);
        }
    }

    function reloadSource() {
        if (mode === "single") {
            photoList = resolvedImagePath ? [resolvedImagePath] : [];
            currentIndex = 0;
            showPath(resolvedImagePath);
        } else {
            syncFromFolderModel();
        }
    }

    function openCurrentPhoto() {
        if (!currentPath)
            return;
        Qt.openUrlExternally(Paths.toFileUrl(currentPath));
    }

    onModeChanged: reloadSource()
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

    // Native QML image folder watcher (zero find / Proc.runCommand spawns)
    FolderListModel {
        id: photosFolderModel
        folder: root.mode === "folder" ? Paths.toFileUrl(root.resolvedFolderPath) : ""
        nameFilters: [
            "*.jpg", "*.jpeg", "*.png", "*.webp", "*.avif",
            "*.JPG", "*.JPEG", "*.PNG", "*.WEBP", "*.AVIF"
        ]
        showDirs: false
        showFiles: true
        showDotAndDotDot: false
        sortField: FolderListModel.Name
        onStatusChanged: {
            if (status === FolderListModel.Ready)
                root.syncFromFolderModel();
        }
        onCountChanged: {
            if (status === FolderListModel.Ready)
                root.syncFromFolderModel();
        }
    }

    Timer {
        id: rotationTimer
        interval: Math.max(1, root.intervalMinutes) * 60000
        repeat: true
        running: root.mode === "folder" && root.intervalMinutes > 0 && root.photoList.length > 1
        onTriggered: root.stepPhoto(1)
    }

    component NavChevron: Item {
        id: nav
        property string iconName: ""
        property bool shown: false
        signal clicked()

        width: Math.max(Theme.iconSizeMedium, Math.round(Theme.iconSize * 1.08 * root.s))
        height: width
        opacity: (shown || navMouse.containsMouse) ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation { duration: 150 }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: navMouse.containsMouse ? card.tokens.overlayScrim(0.60) : card.tokens.overlayScrim(0.40)
            border.width: Math.max(1, Math.round(Theme.spacingXXS / 2))
            border.color: card.tokens.onOverlayText(0.16)
            antialiasing: true
        }

        DIcon {
            anchors.centerIn: parent
            name: nav.iconName
            size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 1.06)
            color: card.tokens.onOverlayText(1.0)
        }

        MouseArea {
            id: navMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: nav.clicked()
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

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

        Column {
            visible: !root.hasPhoto
            anchors.centerIn: parent
            width: parent.width - card.tokens.space(Theme.spacingXL * 1.15, root.s)
            spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "photo_library"
                size: card.tokens.iconPx(Theme.iconSizeLarge, root.s, 1.12)
                color: card.tokens.textTertiary(root.appearance)
            }

            StyledText {
                width: parent.width
                text: root.mode === "single"
                    ? "Set a photo path in Settings"
                    : "Select a folder in Settings"
                color: card.tokens.textSecondary(root.appearance)
                font.family: card.tokens.fontText
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.1)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

        Rectangle {
            visible: root.hasPhoto && root.showCaption
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.round(parent.height * 0.38)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: card.tokens.overlayScrim(0.0) }
                GradientStop { position: 1.0; color: card.tokens.overlayScrim(0.65) }
            }
        }

        Column {
            visible: root.hasPhoto && root.showCaption
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: card.tokens.space(Theme.spacingM, root.s)
            spacing: 1

            StyledText {
                width: parent.width
                text: root.captionTitle
                color: card.tokens.onOverlayText(1.0)
                font.family: card.tokens.fontDisplay
                font.weight: Theme.fontWeightBold
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.12)
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                visible: root.captionSubtitle !== ""
                width: parent.width
                text: root.captionSubtitle
                color: card.tokens.onOverlayText(0.78)
                font.family: card.tokens.fontText
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.0)
                font.features: ({ "tnum": 1 })
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        MouseArea {
            id: surfaceMouse
            anchors.fill: parent
            hoverEnabled: true
            onDoubleClicked: root.openCurrentPhoto()
        }

        NavChevron {
            visible: root.mode === "folder" && root.photoList.length > 1
            shown: surfaceMouse.containsMouse
            anchors.left: parent.left
            anchors.leftMargin: card.tokens.space(Theme.spacingS, root.s)
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron_left"
            onClicked: root.stepPhoto(-1)
        }

        NavChevron {
            visible: root.mode === "folder" && root.photoList.length > 1
            shown: surfaceMouse.containsMouse
            anchors.right: parent.right
            anchors.rightMargin: card.tokens.space(Theme.spacingS, root.s)
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron_right"
            onClicked: root.stepPhoto(1)
        }
    }
}
