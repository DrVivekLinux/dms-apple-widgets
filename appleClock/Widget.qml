import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: Math.round(Theme.spacingXL * 7.5)
    property real defaultHeight: Math.round(Theme.spacingXL * 7.5)
    minWidth: Theme.spacingXL * 5
    minHeight: Theme.spacingXL * 5
    property bool forceSquare: true
    property bool acceptsKeyboardFocus: false

    readonly property string appearance: root.pluginData.appearance ?? "dark" // "dark" | "classic" | "light"
    readonly property bool showSeconds: root.pluginData.showSeconds ?? true
    readonly property string dialLabel: (root.pluginData.dialLabel ?? "").trim()
    readonly property string cardThemeMode: appearance === "light" ? "light" : "dark"
    readonly property bool darkDial: appearance === "dark"
    readonly property string dialMode: darkDial ? "dark" : "light"

    readonly property real s: Math.min(width, height) / card.tokens.baseSize
    readonly property color dialBg: darkDial
        ? card.tokens.overlayScrim(1.0)
        : card.tokens.onOverlayText(1.0)
    readonly property color dialBorder: card.tokens.innerHairline(dialMode)
    readonly property color numeralColor: card.tokens.textPrimary(dialMode)
    readonly property color hourTickColor: Theme.withAlpha(numeralColor, 0.85)
    readonly property color minuteTickColor: Theme.withAlpha(numeralColor, 0.30)
    readonly property color handColor: numeralColor
    readonly property color labelColor: card.tokens.textSecondary(dialMode)
    readonly property color secondHandColor: card.tokens.orange

    property date currentTime: clock.date ?? new Date()

    SystemClock {
        id: clock
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
        onDateChanged: root.currentTime = clock.date
    }

    Connections {
        target: SessionService

        function onSessionResumed() {
            clock.enabled = false;
            clock.enabled = true;
            root.currentTime = new Date();
        }
    }

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.cardThemeMode
        scaleFactor: root.s

        Item {
            id: dialFace
            readonly property real dialDiameter: Math.round(Math.min(parent.width, parent.height) * 0.86)
            readonly property real r: dialDiameter / 2
            readonly property int hours: root.currentTime.getHours()
            readonly property int minutes: root.currentTime.getMinutes()
            readonly property int seconds: root.currentTime.getSeconds()

            width: dialDiameter
            height: dialDiameter
            anchors.centerIn: parent

            // Circular dial surface
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: root.dialBg
                border.width: Math.max(1, Math.round(Theme.spacingXXS / 2))
                border.color: root.dialBorder
                antialiasing: true
            }

            // 60 radial tick marks (12 hour ticks + 48 minute ticks)
            Repeater {
                model: 60

                Item {
                    id: tickSlot
                    required property int index
                    readonly property bool isHour: index % 5 === 0
                    readonly property real tickW: isHour ? Math.max(Theme.outlineWidth * 1.5, Theme.spacingXXS * root.s) : Math.max(Theme.dividerWidth * 0.8, (Theme.spacingXXS * 0.5) * root.s)
                    readonly property real tickH: isHour ? Math.max(Theme.spacingXS, (Theme.spacingS * 0.9) * root.s) : Math.max(Theme.spacingXXS * 1.4, Theme.spacingXS * root.s)
                    readonly property real inset: Math.max(Theme.spacingXS, (Theme.spacingXS * 1.3) * root.s)

                    width: dialFace.width
                    height: dialFace.height
                    transform: Rotation {
                        origin.x: dialFace.r
                        origin.y: dialFace.r
                        angle: tickSlot.index * 6
                    }

                    Rectangle {
                        x: dialFace.r - width / 2
                        y: tickSlot.inset
                        width: tickSlot.tickW
                        height: tickSlot.tickH
                        radius: width / 2
                        color: tickSlot.isHour ? root.hourTickColor : root.minuteTickColor
                        antialiasing: true
                    }
                }
            }

            // 12 numerals
            Repeater {
                model: 12

                StyledText {
                    id: numeral
                    required property int index
                    readonly property int value: index === 0 ? 12 : index
                    readonly property real rad: (index * 30) * Math.PI / 180
                    readonly property real numeralRadius: dialFace.r - Math.max(Theme.spacingL, Theme.spacingXL * root.s)
                    readonly property real boxSize: Math.max(Theme.iconSizeSmall, Theme.iconSize * 0.92 * root.s)

                    x: dialFace.r + numeralRadius * Math.sin(rad) - width / 2
                    y: dialFace.r - numeralRadius * Math.cos(rad) - height / 2
                    width: boxSize
                    height: boxSize
                    text: value.toString()
                    color: root.numeralColor
                    font.family: card.tokens.fontRounded
                    font.weight: Theme.fontWeightBold
                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.0)
                    wrapMode: Text.NoWrap
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            // Optional city label in upper dial half below 12
            StyledText {
                visible: root.dialLabel !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(dialFace.height * 0.285)
                width: dialFace.width * 0.56
                text: root.dialLabel.toUpperCase()
                color: root.labelColor
                font.family: card.tokens.fontText
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.9)
                font.letterSpacing: Math.max(Theme.spacingXXS * 0.15, Theme.spacingXXS * 0.4 * root.s)
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
            }

            // Hour hand: thin stem from center + rounded pill body
            Item {
                id: hourHand
                readonly property real angleDeg: (dialFace.hours % 12) * 30 + dialFace.minutes * 0.5 + dialFace.seconds / 120
                readonly property real stemW: Math.max(Theme.outlineWidthFocused * 0.9, (Theme.spacingXXS * 1.25) * root.s)
                readonly property real pillW: Math.max(Theme.spacingXS, (Theme.spacingS * 0.78) * root.s)
                readonly property real totalLen: dialFace.r * 0.56
                readonly property real stemLen: dialFace.r * 0.16

                width: dialFace.width
                height: dialFace.height
                transform: Rotation {
                    origin.x: dialFace.r
                    origin.y: dialFace.r
                    angle: hourHand.angleDeg
                }

                Rectangle {
                    x: dialFace.r - width / 2
                    y: dialFace.r - hourHand.stemLen
                    width: hourHand.stemW
                    height: hourHand.stemLen
                    radius: width / 2
                    color: root.handColor
                    antialiasing: true
                }

                Rectangle {
                    x: dialFace.r - width / 2
                    y: dialFace.r - hourHand.totalLen
                    width: hourHand.pillW
                    height: hourHand.totalLen - hourHand.stemLen * 0.62
                    radius: width / 2
                    color: root.handColor
                    antialiasing: true
                }
            }

            // Minute hand: thin stem from center + rounded pill body
            Item {
                id: minuteHand
                readonly property real angleDeg: dialFace.minutes * 6 + dialFace.seconds * 0.1
                readonly property real stemW: Math.max(Theme.outlineWidthFocused * 0.9, (Theme.spacingXXS * 1.25) * root.s)
                readonly property real pillW: Math.max(Theme.spacingXS, (Theme.spacingS * 0.7) * root.s)
                readonly property real totalLen: dialFace.r * 0.83
                readonly property real stemLen: dialFace.r * 0.16

                width: dialFace.width
                height: dialFace.height
                transform: Rotation {
                    origin.x: dialFace.r
                    origin.y: dialFace.r
                    angle: minuteHand.angleDeg
                }

                Rectangle {
                    x: dialFace.r - width / 2
                    y: dialFace.r - minuteHand.stemLen
                    width: minuteHand.stemW
                    height: minuteHand.stemLen
                    radius: width / 2
                    color: root.handColor
                    antialiasing: true
                }

                Rectangle {
                    x: dialFace.r - width / 2
                    y: dialFace.r - minuteHand.totalLen
                    width: minuteHand.pillW
                    height: minuteHand.totalLen - minuteHand.stemLen * 0.62
                    radius: width / 2
                    color: root.handColor
                    antialiasing: true
                }
            }

            // Center pivot cap matching hour/minute hands
            Rectangle {
                anchors.centerIn: parent
                width: Math.max(Theme.spacingS * 0.8, (Theme.spacingS * 1.15) * root.s)
                height: width
                radius: width / 2
                color: root.handColor
                antialiasing: true
            }

            // Second hand: thin accent needle + short counterweight tail
            Item {
                id: secondHand
                visible: root.showSeconds
                readonly property real needleW: Math.max(Theme.dividerWidth * 1.1, (Theme.spacingXXS * 0.75) * root.s)
                readonly property real forwardLen: dialFace.r * 0.88
                readonly property real tailLen: dialFace.r * 0.17

                width: dialFace.width
                height: dialFace.height
                transform: Rotation {
                    origin.x: dialFace.r
                    origin.y: dialFace.r
                    angle: dialFace.seconds * 6
                }

                Rectangle {
                    x: dialFace.r - width / 2
                    y: dialFace.r - secondHand.forwardLen
                    width: secondHand.needleW
                    height: secondHand.forwardLen + secondHand.tailLen
                    radius: width / 2
                    color: root.secondHandColor
                    antialiasing: true
                }
            }

            // Accent center cap ring with pinhole dot
            Rectangle {
                visible: root.showSeconds
                anchors.centerIn: parent
                width: Math.max(Theme.spacingXS * 1.1, (Theme.spacingS * 0.78) * root.s)
                height: width
                radius: width / 2
                color: root.secondHandColor
                antialiasing: true

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(Theme.spacingXXS, (Theme.spacingXS * 0.68) * root.s)
                    height: width
                    radius: width / 2
                    color: root.dialBg
                    antialiasing: true
                }
            }
        }
    }
}
