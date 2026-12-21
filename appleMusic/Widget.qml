import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.Services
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
    readonly property bool artworkBackdrop: root.pluginData.artworkBackdrop ?? true
    readonly property bool showProgress: root.pluginData.showProgress ?? true
    readonly property string idleStyle: root.pluginData.idleStyle ?? "pink" // "pink" | "dark"
    readonly property bool hideWhenIdle: root.pluginData.hideWhenIdle ?? false

    readonly property bool isWide: width >= height * 1.45
    readonly property real s: isWide
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.95))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((isWide ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)

    readonly property var player: MprisController.activePlayer
    readonly property bool hasPlayer: player !== null
    readonly property string title: MprisController.stableTitle || (player?.trackTitle ?? "")
    readonly property string artist: MprisController.stableArtist || (player?.trackArtist ?? "")
    readonly property string album: MprisController.stableAlbum || (player?.trackAlbum ?? "")
    readonly property real length: MprisController.activePlayerStableLength
    readonly property real position: player?.positionSupported ? Math.max(0, length > 0 ? Math.min(length, player.position) : player.position) : 0
    readonly property bool canShowProgress: showProgress && hasPlayer && (player?.lengthSupported ?? false) && length > 0
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""
    readonly property bool isPlaying: player ? !!player.isPlaying : false
    readonly property int playerCount: (MprisController.availablePlayers || []).length

    readonly property bool hasArtImage: artUrl !== "" && artProbe.status === Image.Ready
    readonly property bool useArtBackdrop: hasPlayer && artworkBackdrop && hasArtImage
    readonly property bool usePinkIdle: !hasPlayer && idleStyle !== "dark"
    readonly property bool forceWhiteText: useArtBackdrop || usePinkIdle

    readonly property color fgPrimary: forceWhiteText ? "#FFFFFF" : card.tokens.textPrimary(appearance)
    readonly property color fgSecondary: forceWhiteText ? "#B3FFFFFF" : card.tokens.textSecondary(appearance)
    readonly property color fgTertiary: forceWhiteText ? "#73FFFFFF" : card.tokens.textTertiary(appearance)
    readonly property color controlBg: forceWhiteText ? "#29FFFFFF" : (appearance === "light" ? "#14000000" : "#24FFFFFF")
    readonly property color controlHoverBg: forceWhiteText ? "#40FFFFFF" : (appearance === "light" ? "#22000000" : "#38FFFFFF")
    readonly property color borderCol: (useArtBackdrop || usePinkIdle) ? "#29FFFFFF" : card.tokens.cardBorder(appearance)

    readonly property bool shouldHide: hideWhenIdle && !hasPlayer

    opacity: shouldHide ? 0 : 1
    enabled: !shouldHide

    Behavior on opacity {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    Component.onCompleted: MprisController.addPositionRef()
    Component.onDestruction: MprisController.removePositionRef()

    function formatTime(sec) {
        if (!isFinite(sec) || sec < 0)
            return "0:00";
        const total = Math.floor(sec);
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const ss = total % 60;
        const sStr = ss < 10 ? "0" + ss : String(ss);
        if (h > 0)
            return h + ":" + (m < 10 ? "0" + m : String(m)) + ":" + sStr;
        return m + ":" + sStr;
    }

    function cyclePlayer() {
        const list = MprisController.availablePlayers || [];
        if (list.length <= 1)
            return;
        const idx = list.indexOf(root.player);
        const nextIdx = idx >= 0 ? (idx + 1) % list.length : 0;
        if (list[nextIdx])
            MprisController.setActivePlayer(list[nextIdx]);
    }

    function raisePlayer() {
        if (root.player?.canRaise)
            root.player.raise();
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad
        borderColor: root.borderCol

        // Shared art probe for blurred backdrop & status detection
        Image {
            id: artProbe
            anchors.fill: parent
            visible: false
            source: root.artUrl
            asynchronous: true
            retainWhileLoading: true
            cache: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(256, 256)
            layer.enabled: root.useArtBackdrop
        }

        // Blurred album art backdrop (Medium + Small when enabled)
        MultiEffect {
            anchors.fill: parent
            source: artProbe
            visible: root.useArtBackdrop
            blurEnabled: root.useArtBackdrop
            blur: 1.0
            blurMax: 96
            autoPaddingEnabled: false
        }

        // Dark translucent scrim over blurred artwork for crisp white typography
        Rectangle {
            anchors.fill: parent
            visible: root.useArtBackdrop
            color: Qt.rgba(18 / 255, 18 / 255, 22 / 255, 0.58)
        }

        // Classic Apple Music pink-red idle gradient
        Rectangle {
            anchors.fill: parent
            visible: root.usePinkIdle
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: "#FB5C74" }
                GradientStop { position: 1.0; color: "#FA233B" }
            }
        }

        // Content layout switcher
        Loader {
            anchors.fill: parent
            sourceComponent: root.isWide ? mediumLayout : smallLayout
        }
    }

    // Reusable Apple Music pink-red artwork placeholder gradient
    component PinkPlaceholder: Rectangle {
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "#FB5C74" }
            GradientStop { position: 1.0; color: "#FA233B" }
        }

        DIcon {
            anchors.centerIn: parent
            name: "music_note"
            size: Math.max(18, Math.round(Math.min(parent.width, parent.height) * 0.44))
            filled: true
            color: "#E6FFFFFF"
        }
    }

    // Reusable crisp circular transport icon button
    component TransportBtn: Item {
        id: btn
        property string iconName: ""
        property real iconSize: 18
        property bool enabledAction: true
        property bool filledCircle: false
        property color bgColor: filledCircle ? root.controlBg : "transparent"
        property color hoverBgColor: root.controlHoverBg
        property color tintColor: root.fgPrimary
        signal clicked()

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: btnMouse.containsMouse && btn.enabledAction
                ? btn.hoverBgColor
                : btn.bgColor
            antialiasing: true
        }

        DIcon {
            anchors.centerIn: parent
            name: btn.iconName
            size: btn.iconSize
            filled: true
            color: btn.tintColor
            opacity: btn.enabledAction ? 1.0 : 0.35
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.enabledAction
            cursorShape: btn.enabledAction ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: btn.clicked()
        }
    }

    // Layout 1: Medium 2x1 Now Playing Card
    Component {
        id: mediumLayout

        Item {
            anchors.fill: parent
            anchors.margins: Math.round(14 * root.s)

            // Idle centered emblem
            Item {
                visible: !root.hasPlayer
                anchors.fill: parent

                Column {
                    anchors.centerIn: parent
                    spacing: Math.round(6 * root.s)

                    DIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "music_note"
                        size: Math.max(28, Math.round(42 * root.s))
                        filled: true
                        color: root.usePinkIdle ? "#F2FFFFFF" : card.tokens.musicPink
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Not Playing"
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.max(12, Math.round(14 * root.s))
                    }
                }
            }

            // Active player 2-column layout
            Item {
                id: activeContent
                visible: root.hasPlayer
                anchors.fill: parent

                readonly property real artSize: Math.round(height)
                readonly property real artRad: Math.max(8, Math.round(14 * root.s))

                // Left square rounded album art
                Item {
                    id: artBox
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: activeContent.artSize
                    height: activeContent.artSize

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: activeContent.artRad
                        color: "#1F000000"
                        antialiasing: true
                        contentUnderBorder: true

                        PinkPlaceholder {
                            anchors.fill: parent
                            visible: !root.hasArtImage
                        }

                        Image {
                            anchors.fill: parent
                            visible: root.hasArtImage
                            source: root.artUrl
                            asynchronous: true
                            retainWhileLoading: true
                            cache: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(
                                Math.max(1, Math.round(width * (Window.window?.devicePixelRatio ?? Screen.devicePixelRatio))),
                                Math.max(1, Math.round(height * (Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)))
                            )
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: activeContent.artRad
                        color: "transparent"
                        border.width: 1
                        border.color: "#24FFFFFF"
                        antialiasing: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: root.player?.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: !!(root.player?.canRaise)
                        onClicked: root.raisePlayer()
                    }
                }

                // Right column: source badge, metadata, progress, transport
                Item {
                    anchors.left: artBox.right
                    anchors.leftMargin: Math.round(14 * root.s)
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom

                    // Top-right player badge / switcher pill
                    Rectangle {
                        id: sourcePill
                        anchors.top: parent.top
                        anchors.right: parent.right
                        height: Math.max(16, Math.round(20 * root.s))
                        width: pillRow.implicitWidth + Math.round(10 * root.s)
                        radius: height / 2
                        color: root.playerCount > 1
                            ? (pillMouse.containsMouse ? root.controlHoverBg : root.controlBg)
                            : "transparent"
                        antialiasing: true

                        Row {
                            id: pillRow
                            anchors.centerIn: parent
                            spacing: Math.round(3 * root.s)

                            DIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "music_note"
                                size: Math.max(10, Math.round(12 * root.s))
                                filled: true
                                color: root.useArtBackdrop ? "#D9FFFFFF" : card.tokens.musicPink
                            }

                            Text {
                                visible: root.playerCount > 1
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.player?.identity || "Switch"
                                color: root.fgSecondary
                                font.family: card.tokens.fontText
                                font.weight: Font.Medium
                                font.pixelSize: Math.max(8, Math.round(9 * root.s))
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: root.playerCount > 1
                            cursorShape: root.playerCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.cyclePlayer()
                        }
                    }

                    // Track title & artist
                    Column {
                        id: metaCol
                        anchors.left: parent.left
                        anchors.right: sourcePill.left
                        anchors.rightMargin: Math.round(6 * root.s)
                        anchors.top: parent.top
                        anchors.topMargin: Math.round(2 * root.s)
                        spacing: Math.max(1, Math.round(2 * root.s))

                        Text {
                            width: parent.width
                            text: root.title || "Unknown Title"
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(12, Math.round(15 * root.s))
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            width: parent.width
                            text: root.artist || root.album || (root.player?.identity ?? "")
                            color: root.fgSecondary
                            font.family: card.tokens.fontText
                            font.weight: Font.Normal
                            font.pixelSize: Math.max(10, Math.round(12 * root.s))
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }

                    // Progress bar + timestamps
                    Column {
                        id: progressCol
                        visible: root.canShowProgress
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: transportRow.top
                        anchors.bottomMargin: Math.round(8 * root.s)
                        spacing: Math.round(3 * root.s)

                        Item {
                            id: seekTrack
                            width: parent.width
                            height: Math.max(10, Math.round(12 * root.s))

                            readonly property real ratio: root.length > 0 ? Math.max(0, Math.min(1, root.position / root.length)) : 0

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: Math.max(3, Math.round(3.5 * root.s))
                                radius: height / 2
                                color: "#38FFFFFF"
                                antialiasing: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(0, parent.width * seekTrack.ratio)
                                    radius: height / 2
                                    color: root.fgPrimary
                                    antialiasing: true
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !!(root.player?.canSeek) && root.length > 0
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: mouse => {
                                    if (!root.player?.canSeek || root.length <= 0)
                                        return;
                                    const frac = Math.max(0, Math.min(1, mouse.x / width));
                                    const targetSec = frac * root.length;
                                    root.player.seek(targetSec - root.player.position);
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: Math.max(10, Math.round(12 * root.s))

                            Text {
                                anchors.left: parent.left
                                text: root.formatTime(root.position)
                                color: root.fgSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
                                font.features: ({ "tnum": 1 })
                            }

                            Text {
                                anchors.right: parent.right
                                text: "-" + root.formatTime(Math.max(0, root.length - root.position))
                                color: root.fgSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }

                    // Transport controls row
                    Row {
                        id: transportRow
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        spacing: Math.round(12 * root.s)

                        TransportBtn {
                            width: Math.max(24, Math.round(30 * root.s))
                            height: width
                            iconName: "skip_previous"
                            iconSize: Math.max(16, Math.round(21 * root.s))
                            enabledAction: !!(root.player?.canGoPrevious || root.player?.canSeek)
                            onClicked: MprisController.previousOrRewind()
                        }

                        TransportBtn {
                            width: Math.max(28, Math.round(36 * root.s))
                            height: width
                            iconName: root.isPlaying ? "pause" : "play_arrow"
                            iconSize: Math.max(19, Math.round(24 * root.s))
                            filledCircle: true
                            enabledAction: !!(root.player?.canTogglePlaying)
                            onClicked: MprisController.playPause()
                        }

                        TransportBtn {
                            width: Math.max(24, Math.round(30 * root.s))
                            height: width
                            iconName: "skip_next"
                            iconSize: Math.max(16, Math.round(21 * root.s))
                            enabledAction: !!(root.player?.canGoNext)
                            onClicked: MprisController.next()
                        }
                    }
                }
            }
        }
    }

    // Layout 2: Small 1x1 Album Tile
    Component {
        id: smallLayout

        Item {
            id: smallRoot
            anchors.fill: parent

            // Full-bleed album art or pink idle gradient
            Item {
                visible: root.hasPlayer
                anchors.fill: parent

                PinkPlaceholder {
                    anchors.fill: parent
                    visible: !root.hasArtImage
                }

                Image {
                    anchors.fill: parent
                    visible: root.hasArtImage
                    source: root.artUrl
                    asynchronous: true
                    retainWhileLoading: true
                    cache: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(
                        Math.max(1, Math.round(width * (Window.window?.devicePixelRatio ?? Screen.devicePixelRatio))),
                        Math.max(1, Math.round(height * (Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)))
                    )
                }

                // Bottom dark gradient scrim for readable title/artist
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Math.round(parent.height * 0.60)
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 1.0; color: "#D9000000" }
                    }
                }

                // Click album art to raise player
                MouseArea {
                    anchors.fill: parent
                    enabled: !!(root.player?.canRaise)
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.raisePlayer()
                }

                // Bottom-left metadata + bottom-right frosted Play/Pause
                Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Math.round(12 * root.s)
                    spacing: Math.round(8 * root.s)

                    Column {
                        width: parent.width - playTileBtn.width - parent.spacing
                        anchors.bottom: parent.bottom
                        spacing: 1

                        Text {
                            width: parent.width
                            text: root.title || "Unknown Title"
                            color: "#FFFFFF"
                            font.family: card.tokens.fontDisplay
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.max(10.5, Math.round(12.5 * root.s))
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.artist || root.album || (root.player?.identity ?? "")
                            color: "#BFFFFFFF"
                            font.family: card.tokens.fontText
                            font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }
                    }

                    TransportBtn {
                        id: playTileBtn
                        anchors.bottom: parent.bottom
                        width: Math.max(26, Math.round(30 * root.s))
                        height: width
                        iconName: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: Math.max(16, Math.round(19 * root.s))
                        filledCircle: true
                        bgColor: "#40000000"
                        hoverBgColor: "#66000000"
                        tintColor: "#FFFFFF"
                        enabledAction: !!(root.player?.canTogglePlaying)
                        onClicked: MprisController.playPause()
                    }
                }
            }

            // Idle small tile
            Column {
                visible: !root.hasPlayer
                anchors.centerIn: parent
                spacing: Math.round(6 * root.s)

                DIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "music_note"
                    size: Math.max(30, Math.round(44 * root.s))
                    filled: true
                    color: root.usePinkIdle ? "#F2FFFFFF" : card.tokens.musicPink
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Not Playing"
                    color: root.fgPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.max(11, Math.round(13 * root.s))
                }
            }
        }
    }
}
