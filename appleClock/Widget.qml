import QtQuick
import Quickshell
import qs.Services
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property real defaultWidth: 180
    property real defaultHeight: 180
    minWidth: 120
    minHeight: 120
    property bool forceSquare: true
    property bool acceptsKeyboardFocus: false

    readonly property string appearance: root.pluginData.appearance ?? "dark" // "dark" | "classic" | "light"
    readonly property bool showSeconds: root.pluginData.showSeconds ?? true
    readonly property string dialLabel: (root.pluginData.dialLabel ?? "").trim()
    readonly property string cardThemeMode: appearance === "light" ? "light" : "dark"
    readonly property bool darkDial: appearance === "dark"

    readonly property real s: Math.min(width, height) / card.tokens.baseSize
    readonly property color dialBg: darkDial ? "#000000" : "#FFFFFF"
    readonly property color dialBorder: darkDial ? "#14FFFFFF" : "#12000000"
    readonly property color numeralColor: darkDial ? "#FFFFFF" : "#1C1C1E"
    readonly property color hourTickColor: darkDial ? "#D9FFFFFF" : "#BF1C1C1E"
    readonly property color minuteTickColor: darkDial ? "#52FFFFFF" : "#403C3C43"
    readonly property color handColor: darkDial ? "#FFFFFF" : "#1C1C1E"
    readonly property color labelColor: darkDial ? card.tokens.darkTextSecondary : card.tokens.lightTextSecondary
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
                border.width: 1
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
                    readonly property real tickW: isHour ? Math.max(1.5, 2.0 * root.s) : Math.max(0.8, 1.0 * root.s)
                    readonly property real tickH: isHour ? Math.max(5.5, 7.2 * root.s) : Math.max(3.0, 4.0 * root.s)
                    readonly property real inset: Math.max(3.5, 5.2 * root.s)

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

            // 12 numerals in SF Pro Rounded Bold
            Repeater {
                model: 12

                Text {
                    id: numeral
                    required property int index
                    readonly property int value: index === 0 ? 12 : index
                    readonly property real rad: (index * 30) * Math.PI / 180
                    readonly property real numeralRadius: dialFace.r - Math.max(17, 23.5 * root.s)
                    readonly property real boxSize: Math.max(16, 22 * root.s)

                    x: dialFace.r + numeralRadius * Math.sin(rad) - width / 2
                    y: dialFace.r - numeralRadius * Math.cos(rad) - height / 2 - (0.3 * root.s)
                    width: boxSize
                    height: boxSize
                    text: value.toString()
                    color: root.numeralColor
                    font.family: card.tokens.fontRounded
                    font.weight: Font.Bold
                    font.pixelSize: Math.max(10, Math.round(14.5 * root.s))
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            // Optional macOS City Clock label in upper dial half below 12
            Text {
                visible: root.dialLabel !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(dialFace.height * 0.285)
                width: dialFace.width * 0.56
                text: root.dialLabel.toUpperCase()
                color: root.labelColor
                font.family: card.tokens.fontText
                font.weight: Font.DemiBold
                font.pixelSize: Math.max(7, Math.round(9 * root.s))
                font.letterSpacing: Math.max(0.4, 0.8 * root.s)
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
            }

            // Hour hand: thin stem from center + rounded pill body
            Item {
                id: hourHand
                readonly property real angleDeg: (dialFace.hours % 12) * 30 + dialFace.minutes * 0.5 + dialFace.seconds / 120
                readonly property real stemW: Math.max(1.8, 2.5 * root.s)
                readonly property real pillW: Math.max(4.4, 6.2 * root.s)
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
                readonly property real stemW: Math.max(1.8, 2.5 * root.s)
                readonly property real pillW: Math.max(4.0, 5.6 * root.s)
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
                width: Math.max(6.5, 9.2 * root.s)
                height: width
                radius: width / 2
                color: root.handColor
                antialiasing: true
            }

            // Second hand: thin orange needle + short counterweight tail
            Item {
                id: secondHand
                visible: root.showSeconds
                readonly property real needleW: Math.max(1.1, 1.5 * root.s)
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

            // Orange center cap ring with pinhole dot
            Rectangle {
                visible: root.showSeconds
                anchors.centerIn: parent
                width: Math.max(4.5, 6.2 * root.s)
                height: width
                radius: width / 2
                color: root.secondHandColor
                antialiasing: true

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(2.0, 2.7 * root.s)
                    height: width
                    radius: width / 2
                    color: root.dialBg
                    antialiasing: true
                }
            }
        }
    }
}
