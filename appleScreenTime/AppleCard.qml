import QtQuick
import Quickshell.Widgets

Item {
    id: root

    property string themeMode: "dark" // "dark" | "light"
    property real scaleFactor: Math.min(width, height) / tokens.baseSize
    property real cardRadius: Math.round(tokens.smallRadius * scaleFactor)
    property color fillColor: tokens.cardBg(themeMode)
    property color borderColor: tokens.cardBorder(themeMode)
    default property alias content: contentContainer.data

    readonly property AppleTokens tokens: AppleTokens {}

    ClippingRectangle {
        id: clipRoot
        anchors.fill: parent
        radius: root.cardRadius
        color: root.fillColor
        antialiasing: true
        contentUnderBorder: true

        Item {
            id: contentContainer
            anchors.fill: parent
        }
    }

    Rectangle {
        id: specularBorder
        anchors.fill: parent
        z: 99
        color: "transparent"
        radius: root.cardRadius
        border.width: 1
        border.color: root.borderColor
        antialiasing: true
    }
}
