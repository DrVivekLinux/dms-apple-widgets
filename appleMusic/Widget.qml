import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.Common
import qs.Services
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

    readonly property color fgPrimary: forceWhiteText ? card.tokens.onOverlayText(1.0) : card.tokens.textPrimary(appearance)
    readonly property color fgSecondary: forceWhiteText ? card.tokens.onOverlayText(0.72) : card.tokens.textSecondary(appearance)
    readonly property color controlBg: forceWhiteText ? card.tokens.onOverlayText(0.16) : card.tokens.subtleFill(appearance, 0.14)
    readonly property color controlHoverBg: forceWhiteText ? card.tokens.onOverlayText(0.25) : card.tokens.subtleFill(appearance, 0.22)
    readonly property color borderCol: (useArtBackdrop || usePinkIdle) ? card.tokens.onOverlayText(0.16) : card.tokens.cardBorder(appearance)
    readonly property color accentTop: Qt.lighter(card.tokens.musicPink, 1.18)
    readonly property color accentBottom: Qt.darker(card.tokens.musicPink, 1.12)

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

        Image {
            id: artProbe
            anchors.fill: parent
            visible: false
            source: root.artUrl
            asynchronous: true
            retainWhileLoading: true
            cache: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(
                Math.max(1, Math.round(width * (Window.window?.devicePixelRatio ?? Screen.devicePixelRatio))),
                Math.max(1, Math.round(height * (Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)))
            )
            layer.enabled: root.useArtBackdrop
        }

        MultiEffect {
            anchors.fill: parent
            source: artProbe
            visible: root.useArtBackdrop
            blurEnabled: root.useArtBackdrop
            blur: 1.0
            blurMax: 96
            autoPaddingEnabled: false
        }

        Rectangle {
            anchors.fill: parent
            visible: root.useArtBackdrop
            color: card.tokens.overlayScrim(0.58)
        }

        Rectangle {
            anchors.fill: parent
            visible: root.usePinkIdle
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: root.accentTop }
                GradientStop { position: 1.0; color: root.accentBottom }
            }
        }

        Loader {
            anchors.fill: parent
            sourceComponent: root.isWide ? mediumLayout : smallLayout
        }
    }

    component PinkPlaceholder: Rectangle {
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: root.accentTop }
            GradientStop { position: 1.0; color: root.accentBottom }
        }

        DIcon {
            anchors.centerIn: parent
            name: "music_note"
            size: Math.max(Theme.iconSizeMedium, Math.round(Math.min(parent.width, parent.height) * 0.44))
            filled: true
            color: card.tokens.onOverlayText(0.90)
        }
    }

    component TransportBtn: Item {
        id: btn
        property string iconName: ""
        property real iconSize: Theme.iconSizeMedium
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

    Component {
        id: mediumLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingM * 1.15, root.s)

            Item {
                visible: !root.hasPlayer
                anchors.fill: parent

                Column {
                    anchors.centerIn: parent
                    spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                    DIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "music_note"
                        size: card.tokens.iconPx(Theme.iconSizeLarge, root.s, 1.3)
                        filled: true
                        color: root.usePinkIdle ? card.tokens.onOverlayText(0.95) : card.tokens.musicPink
                    }

                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Not Playing"
                        color: root.fgPrimary
                        font.family: card.tokens.fontDisplay
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.0)
                        wrapMode: Text.NoWrap
                    }
                }
            }

            Item {
                id: activeContent
                visible: root.hasPlayer
                anchors.fill: parent

                readonly property real artSize: Math.round(height)
                readonly property real artRad: Math.max(Theme.cornerRadiusXS, Math.round(Theme.cornerRadiusL * root.s))

                Item {
                    id: artBox
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: activeContent.artSize
                    height: activeContent.artSize

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: activeContent.artRad
                        color: card.tokens.overlayScrim(0.14)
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
                        border.width: Math.max(1, Math.round(Theme.spacingXXS / 2))
                        border.color: card.tokens.onOverlayText(0.14)
                        antialiasing: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: root.player?.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: !!(root.player?.canRaise)
                        onClicked: root.raisePlayer()
                    }
                }

                Item {
                    anchors.left: artBox.right
                    anchors.leftMargin: card.tokens.space(Theme.spacingM * 1.15, root.s)
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom

                    Rectangle {
                        id: sourcePill
                        anchors.top: parent.top
                        anchors.right: parent.right
                        height: Math.max(Theme.iconSizeSmall, Math.round(Theme.iconSizeMedium * root.s))
                        width: pillRow.implicitWidth + card.tokens.space(Theme.spacingS * 1.2, root.s)
                        radius: height / 2
                        color: root.playerCount > 1
                            ? (pillMouse.containsMouse ? root.controlHoverBg : root.controlBg)
                            : "transparent"
                        antialiasing: true

                        Row {
                            id: pillRow
                            anchors.centerIn: parent
                            spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

                            DIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "music_note"
                                size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.75)
                                filled: true
                                color: root.useArtBackdrop ? card.tokens.onOverlayText(0.85) : card.tokens.musicPink
                            }

                            StyledText {
                                visible: root.playerCount > 1
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.player?.identity || "Switch"
                                color: root.fgSecondary
                                font.family: card.tokens.fontText
                                font.weight: Theme.fontWeightMedium
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.9)
                                wrapMode: Text.NoWrap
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

                    Column {
                        id: metaCol
                        anchors.left: parent.left
                        anchors.right: sourcePill.left
                        anchors.rightMargin: card.tokens.space(Theme.spacingS * 0.75, root.s)
                        anchors.top: parent.top
                        anchors.topMargin: card.tokens.space(Theme.spacingXXS, root.s)
                        spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                        StyledText {
                            width: parent.width
                            text: root.title || "Unknown Title"
                            color: root.fgPrimary
                            font.family: card.tokens.fontDisplay
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.07)
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        StyledText {
                            width: parent.width
                            text: root.artist || root.album || (root.player?.identity ?? "")
                            color: root.fgSecondary
                            font.family: card.tokens.fontText
                            font.weight: Theme.fontWeight
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }

                    Column {
                        id: progressCol
                        visible: root.canShowProgress
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: transportRow.top
                        anchors.bottomMargin: card.tokens.space(Theme.spacingS, root.s)
                        spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

                        Item {
                            id: seekTrack
                            width: parent.width
                            height: Math.max(Theme.spacingS * 1.25, card.tokens.space(Theme.spacingM, root.s))

                            readonly property real ratio: root.length > 0 ? Math.max(0, Math.min(1, root.position / root.length)) : 0

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: Math.max(Theme.spacingXXS * 1.5, Math.round(Theme.spacingXS * 0.9 * root.s))
                                radius: height / 2
                                color: root.forceWhiteText ? card.tokens.onOverlayText(0.22) : card.tokens.subtleFill(root.appearance, 0.20)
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
                            height: Math.max(Theme.fontSizeXSmall, card.tokens.space(Theme.spacingM, root.s))

                            StyledText {
                                anchors.left: parent.left
                                text: root.formatTime(root.position)
                                color: root.fgSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.95)
                                font.features: ({ "tnum": 1 })
                                wrapMode: Text.NoWrap
                            }

                            StyledText {
                                anchors.right: parent.right
                                text: "-" + root.formatTime(Math.max(0, root.length - root.position))
                                color: root.fgSecondary
                                font.family: card.tokens.fontText
                                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.95)
                                font.features: ({ "tnum": 1 })
                                wrapMode: Text.NoWrap
                            }
                        }
                    }

                    Row {
                        id: transportRow
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        spacing: card.tokens.space(Theme.spacingM, root.s)

                        TransportBtn {
                            width: Math.max(Theme.iconSize, Math.round(Theme.iconSizeLarge * 0.94 * root.s))
                            height: width
                            iconName: "skip_previous"
                            iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.05)
                            enabledAction: !!(root.player?.canGoPrevious || root.player?.canSeek)
                            onClicked: MprisController.previousOrRewind()
                        }

                        TransportBtn {
                            width: Math.max(Theme.iconSize * 1.15, Math.round(Theme.iconSizeLarge * 1.12 * root.s))
                            height: width
                            iconName: root.isPlaying ? "pause" : "play_arrow"
                            iconSize: card.tokens.iconPx(Theme.iconSize, root.s, 1.0)
                            filledCircle: true
                            enabledAction: !!(root.player?.canTogglePlaying)
                            onClicked: MprisController.playPause()
                        }

                        TransportBtn {
                            width: Math.max(Theme.iconSize, Math.round(Theme.iconSizeLarge * 0.94 * root.s))
                            height: width
                            iconName: "skip_next"
                            iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 1.05)
                            enabledAction: !!(root.player?.canGoNext)
                            onClicked: MprisController.next()
                        }
                    }
                }
            }
        }
    }

    Component {
        id: smallLayout

        Item {
            anchors.fill: parent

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

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Math.round(parent.height * 0.60)
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: card.tokens.overlayScrim(0.0) }
                        GradientStop { position: 1.0; color: card.tokens.overlayScrim(0.85) }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !!(root.player?.canRaise)
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.raisePlayer()
                }

                Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: card.tokens.space(Theme.spacingM, root.s)
                    spacing: card.tokens.space(Theme.spacingS, root.s)

                    Column {
                        width: parent.width - playTileBtn.width - parent.spacing
                        anchors.bottom: parent.bottom
                        spacing: 1

                        StyledText {
                            width: parent.width
                            text: root.title || "Unknown Title"
                            color: card.tokens.onOverlayText(1.0)
                            font.family: card.tokens.fontDisplay
                            font.weight: Theme.fontWeightMedium
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.04)
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        StyledText {
                            width: parent.width
                            text: root.artist || root.album || (root.player?.identity ?? "")
                            color: card.tokens.onOverlayText(0.75)
                            font.family: card.tokens.fontText
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                            wrapMode: Text.NoWrap
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }
                    }

                    TransportBtn {
                        id: playTileBtn
                        anchors.bottom: parent.bottom
                        width: Math.max(Theme.iconSize, Math.round(Theme.iconSizeLarge * 0.94 * root.s))
                        height: width
                        iconName: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: card.tokens.iconPx(Theme.iconSizeMedium, root.s, 0.95)
                        filledCircle: true
                        bgColor: card.tokens.overlayScrim(0.32)
                        hoverBgColor: card.tokens.overlayScrim(0.48)
                        tintColor: card.tokens.onOverlayText(1.0)
                        enabledAction: !!(root.player?.canTogglePlaying)
                        onClicked: MprisController.playPause()
                    }
                }
            }

            Column {
                visible: !root.hasPlayer
                anchors.centerIn: parent
                spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                DIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "music_note"
                    size: card.tokens.iconPx(Theme.iconSizeLarge, root.s, 1.38)
                    filled: true
                    color: root.usePinkIdle ? card.tokens.onOverlayText(0.95) : card.tokens.musicPink
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Not Playing"
                    color: root.fgPrimary
                    font.family: card.tokens.fontDisplay
                    font.weight: Theme.fontWeightMedium
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.08)
                    wrapMode: Text.NoWrap
                }
            }
        }
    }
}
