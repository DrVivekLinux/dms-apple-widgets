import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import qs.Common
import qs.Services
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
    readonly property string layout: root.pluginData.layout ?? "auto" // "auto" | "rings" | "hero" | "list"
    readonly property bool showEmptySlots: root.pluginData.showEmptySlots ?? true
    readonly property bool showDetails: root.pluginData.showDetails ?? true
    readonly property bool isWide: width >= height * 1.45

    readonly property string effectiveLayout: {
        if (layout === "hero")
            return "hero";
        if (layout === "list")
            return "list";
        return isWide ? "rings-wide" : "rings-grid";
    }

    readonly property real s: isWide
        ? Math.min(height / card.tokens.baseSize, width / (card.tokens.baseSize * 1.9))
        : Math.min(width, height) / card.tokens.baseSize
    readonly property real cardRad: Math.round((isWide ? card.tokens.mediumRadius : card.tokens.smallRadius) * s)

    readonly property color textPrimary: card.tokens.textPrimary(appearance)
    readonly property color textSecondary: card.tokens.textSecondary(appearance)
    readonly property color textTertiary: card.tokens.textTertiary(appearance)
    readonly property color trackColor: card.tokens.subtleFill(appearance, 0.14)
    readonly property color emptyTrackColor: card.tokens.subtleFill(appearance, 0.08)
    readonly property color badgeCutoutColor: card.tokens.cardBg(appearance)

    Component.onCompleted: BatteryService.addRef()
    Component.onDestruction: BatteryService.removeRef()

    function levelColor(percentage, charging) {
        if (charging)
            return card.tokens.green;
        if (percentage <= 10)
            return card.tokens.red;
        if (percentage <= 20)
            return card.tokens.yellow;
        return card.tokens.green;
    }

    function mapBtIcon(btIcon, fallbackName) {
        const s = ((btIcon || "") + " " + (fallbackName || "")).toLowerCase();
        if (s.includes("headphone") || s.includes("airpod") || s.includes("buds") || s.includes("ear"))
            return "headphones";
        if (s.includes("headset"))
            return "headset_mic";
        if (s.includes("mouse"))
            return "mouse";
        if (s.includes("keyboard"))
            return "keyboard";
        if (s.includes("gaming") || s.includes("gamepad") || s.includes("joystick") || s.includes("controller"))
            return "sports_esports";
        if (s.includes("phone"))
            return "smartphone";
        if (s.includes("speaker") || s.includes("audio"))
            return "speaker";
        if (s.includes("watch"))
            return "watch";
        if (s.includes("tablet"))
            return "tablet";
        return "bluetooth";
    }

    function formatLaptopDetail(dev) {
        if (!dev)
            return "";
        const parts = [];
        if (dev.charging) {
            parts.push("Charging");
        } else if (dev.pluggedIn) {
            parts.push("On AC");
        }
        if (dev.timeText && dev.timeText !== "Unknown") {
            parts.push(dev.timeText);
        }
        const rate = Math.abs(dev.watts || 0);
        if (isFinite(rate) && rate >= 0.1) {
            const w = rate >= 10 ? Math.round(rate).toString() : rate.toFixed(1);
            parts.push((dev.charging ? "+" : "-") + w + "W");
        }
        return parts.join(" · ");
    }

    readonly property var devices: {
        const list = [];
        const seenKeys = {};
        const seenNames = {};

        function pushUnique(entry) {
            if (!entry || entry.unknown || !(entry.percentage > 0))
                return;
            const k = (entry.key || "").toLowerCase();
            const n = (entry.name || "").trim().toLowerCase();
            if ((k && seenKeys[k]) || (n && seenNames[n]))
                return;
            if (k)
                seenKeys[k] = true;
            if (n)
                seenNames[n] = true;
            list.push(entry);
        }

        if (BatteryService.batteryAvailable) {
            const pct = Math.round(BatteryService.batteryLevel);
            if (pct > 0) {
                pushUnique({
                    key: "system",
                    name: "Laptop",
                    percentage: Math.max(0, Math.min(100, pct)),
                    charging: BatteryService.isCharging,
                    pluggedIn: BatteryService.isPluggedIn,
                    timeText: BatteryService.formatTimeRemaining(),
                    watts: BatteryService.changeRate,
                    iconName: "laptop_mac",
                    isSystem: true,
                    unknown: false
                });
            }
        }

        const peripherals = BatteryService.peripheralDevices || [];
        for (let i = 0; i < peripherals.length; i++) {
            const p = peripherals[i];
            if (!p || p.unknown || !(p.percentage > 0))
                continue;
            pushUnique({
                key: p.key || ("periph-" + i),
                name: p.name || "Device",
                percentage: Math.max(0, Math.min(100, Math.round(p.percentage))),
                charging: !!p.charging,
                pluggedIn: false,
                timeText: "",
                watts: 0,
                iconName: p.icon || "bluetooth",
                isSystem: false,
                unknown: false
            });
        }

        const btPeripherals = BatteryService.bluetoothDevices || [];
        for (let i = 0; i < btPeripherals.length; i++) {
            const b = btPeripherals[i];
            if (!b || b.unknown || !(b.percentage > 0))
                continue;
            pushUnique({
                key: b.key || ("bt-svc-" + i),
                name: b.name || "Bluetooth",
                percentage: Math.max(0, Math.min(100, Math.round(b.percentage))),
                charging: !!b.charging,
                pluggedIn: false,
                timeText: "",
                watts: 0,
                iconName: b.icon || "bluetooth",
                isSystem: false,
                unknown: false
            });
        }

        const btAll = BluetoothService.allDevicesWithBattery || [];
        for (let i = 0; i < btAll.length; i++) {
            const d = btAll[i];
            if (!d || !d.batteryAvailable || !(d.battery > 0))
                continue;
            const pct = Math.max(0, Math.min(100, Math.round(d.battery * 100)));
            const label = d.name || d.deviceName || "Bluetooth";
            pushUnique({
                key: d.address || d.dbusPath || ("bt-raw-" + i),
                name: label,
                percentage: pct,
                charging: false,
                pluggedIn: false,
                timeText: "",
                watts: 0,
                iconName: mapBtIcon(d.icon, label),
                isSystem: false,
                unknown: false
            });
        }

        return list.slice(0, 4);
    }

    readonly property var slots4: {
        const out = [];
        for (let i = 0; i < 4; i++) {
            out.push(i < devices.length ? devices[i] : null);
        }
        return out;
    }

    readonly property var primaryDevice: devices.length > 0 ? devices[0] : null

    AppleCard {
        id: card
        anchors.fill: parent
        themeMode: root.appearance
        scaleFactor: root.s
        cardRadius: root.cardRad

        Loader {
            anchors.fill: parent
            sourceComponent: {
                switch (root.effectiveLayout) {
                case "rings-wide":
                    return ringsWideLayout;
                case "hero":
                    return heroLayout;
                case "list":
                    return listLayout;
                default:
                    return ringsGridLayout;
                }
            }
        }
    }

    // Reusable Apple Battery Ring (GPU-accelerated QtQuick.Shapes with 4x MSAA)
    component BatteryRing: Item {
        id: ring

        property var device: null
        property bool showEmpty: true
        property real strokeWidth: Math.max(Theme.spacingXS, Math.round(width * 0.115))
        property real iconSize: Math.round(width * 0.36)

        readonly property bool occupied: device !== null
        readonly property real pct: occupied ? Math.max(0, Math.min(100, device.percentage)) : 0
        readonly property bool charging: occupied && !!device.charging
        readonly property color activeColor: occupied ? root.levelColor(pct, charging) : root.emptyTrackColor
        readonly property real arcRadius: Math.max(Theme.spacingXS, (Math.min(width, height) - strokeWidth) / 2)

        visible: occupied || showEmpty

        Shape {
            id: ringShape
            anchors.fill: parent
            layer.enabled: true
            layer.samples: 4

            ShapePath {
                fillColor: "transparent"
                strokeColor: ring.occupied ? root.trackColor : root.emptyTrackColor
                strokeWidth: ring.strokeWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: ringShape.width / 2
                    centerY: ringShape.height / 2
                    radiusX: ring.arcRadius
                    radiusY: ring.arcRadius
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: ring.occupied ? ring.activeColor : "transparent"
                strokeWidth: ring.strokeWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: ringShape.width / 2
                    centerY: ringShape.height / 2
                    radiusX: ring.arcRadius
                    radiusY: ring.arcRadius
                    startAngle: -90
                    sweepAngle: !ring.occupied ? 0 : (ring.pct >= 100 ? 359.9 : (ring.pct / 100) * 360)

                    Behavior on sweepAngle {
                        NumberAnimation {
                            duration: 380
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }

        DIcon {
            visible: ring.occupied
            anchors.centerIn: parent
            name: ring.device?.iconName || "battery_full"
            size: ring.iconSize
            color: root.textPrimary
        }

        Rectangle {
            visible: ring.charging
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -Math.round(ring.strokeWidth * 0.28)
            width: Math.max(Theme.spacingM, Math.round(ring.strokeWidth * 1.9))
            height: width
            radius: width / 2
            color: root.badgeCutoutColor
            antialiasing: true

            DIcon {
                anchors.centerIn: parent
                name: "bolt"
                size: Math.max(Theme.spacingS, Math.round(parent.width * 0.78))
                filled: true
                color: card.tokens.green
            }
        }
    }

    // Layout 1: Small 2x2 Rings
    Component {
        id: ringsGridLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingL, root.s)

            Grid {
                id: ringGrid
                anchors.centerIn: parent
                columns: 2
                rows: 2
                spacing: card.tokens.space(Theme.spacingM * 1.15, root.s)

                readonly property real cellSize: Math.floor((Math.min(parent.width, parent.height) - spacing) / 2)

                Repeater {
                    model: root.slots4

                    Item {
                        id: gridCell
                        required property var modelData
                        width: ringGrid.cellSize
                        height: ringGrid.cellSize

                        BatteryRing {
                            anchors.fill: parent
                            device: gridCell.modelData
                            showEmpty: root.showEmptySlots
                        }
                    }
                }
            }
        }
    }

    // Layout 2: Medium 4-Across Rings with tabular % underneath
    Component {
        id: ringsWideLayout

        Item {
            anchors.fill: parent
            anchors.leftMargin: card.tokens.space(Theme.spacingL, root.s)
            anchors.rightMargin: card.tokens.space(Theme.spacingL, root.s)
            anchors.topMargin: card.tokens.space(Theme.spacingM * 1.1, root.s)
            anchors.bottomMargin: card.tokens.space(Theme.spacingM * 1.1, root.s)

            Row {
                id: wideRow
                anchors.centerIn: parent
                spacing: card.tokens.space(Theme.spacingM * 1.15, root.s)

                readonly property real ringSize: Math.min(
                    Math.floor((parent.width - spacing * 3) / 4),
                    Math.floor(parent.height * 0.68)
                )

                Repeater {
                    model: root.slots4

                    Column {
                        id: colSlot
                        required property var modelData
                        width: wideRow.ringSize
                        spacing: card.tokens.space(Theme.spacingS, root.s)

                        BatteryRing {
                            width: parent.width
                            height: parent.width
                            device: colSlot.modelData
                            showEmpty: root.showEmptySlots
                        }

                        StyledText {
                            width: parent.width
                            height: Math.max(Theme.spacingM, Math.round(Theme.spacingL * 1.12 * root.s))
                            text: colSlot.modelData ? (colSlot.modelData.percentage + "%") : ""
                            color: root.textPrimary
                            font.family: card.tokens.fontRounded
                            font.weight: Theme.fontWeightBold
                            font.pixelSize: card.tokens.fontPx(Theme.fontSizeMedium, root.s, 1.05)
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.NoWrap
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }
    }

    // Layout 3: Single Hero
    Component {
        id: heroLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingL, root.s)

            Column {
                id: heroCol
                anchors.centerIn: parent
                spacing: card.tokens.space(Theme.spacingS, root.s)

                readonly property real ringSize: Math.min(
                    Math.floor(parent.width * 0.56),
                    Math.floor(parent.height * (root.showDetails ? 0.52 : 0.60))
                )

                BatteryRing {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: heroCol.ringSize
                    height: heroCol.ringSize
                    device: root.primaryDevice
                    showEmpty: true
                    strokeWidth: Math.max(Theme.spacingS * 0.75, Math.round(width * 0.11))
                    iconSize: Math.round(width * 0.36)
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Math.max(1, card.tokens.space(Theme.spacingXXS, root.s))

                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.primaryDevice ? (root.primaryDevice.percentage + "%") : "--%"
                        color: root.textPrimary
                        font.family: card.tokens.fontRounded
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: Math.max(Theme.fontSizeLarge, Math.round(Theme.fontSizeXXLarge * root.s))
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.NoWrap
                    }

                    StyledText {
                        visible: root.showDetails && root.primaryDevice !== null
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(Theme.spacingXL * 4, root.width - card.tokens.space(Theme.spacingXL * 1.3, root.s))
                        text: root.primaryDevice?.isSystem
                            ? (root.formatLaptopDetail(root.primaryDevice) || root.primaryDevice.name)
                            : (root.primaryDevice?.name || "")
                        color: root.textSecondary
                        font.family: card.tokens.fontText
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 1.05)
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // Layout 4: List
    Component {
        id: listLayout

        Item {
            anchors.fill: parent
            anchors.margins: card.tokens.space(Theme.spacingM * 1.15, root.s)

            StyledText {
                visible: root.devices.length === 0
                anchors.centerIn: parent
                text: "No batteries detected"
                color: root.textTertiary
                font.family: card.tokens.fontText
                font.weight: Theme.fontWeightMedium
                font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 1.0)
                wrapMode: Text.NoWrap
            }

            Column {
                id: rowsCol
                visible: root.devices.length > 0
                anchors.fill: parent
                spacing: card.tokens.space(Theme.spacingS, root.s)

                Repeater {
                    model: root.devices

                    Column {
                        id: devRow
                        required property var modelData
                        width: rowsCol.width
                        spacing: card.tokens.space(Theme.spacingXS * 0.75, root.s)

                        readonly property color barColor: root.levelColor(modelData.percentage, modelData.charging)

                        Item {
                            width: parent.width
                            height: Math.max(Theme.iconSizeSmall, Math.round(Theme.iconSizeMedium * 0.9 * root.s))

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: card.tokens.space(Theme.spacingS * 0.75, root.s)

                                DIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: devRow.modelData.iconName || "battery_full"
                                    size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.88)
                                    color: root.textSecondary
                                }

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(Theme.spacingXL * 1.6, rowsCol.width * 0.48)
                                    text: devRow.modelData.name
                                    color: root.textPrimary
                                    font.family: card.tokens.fontText
                                    font.weight: Theme.fontWeightMedium
                                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.96)
                                    wrapMode: Text.NoWrap
                                    elide: Text.ElideRight
                                }
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: card.tokens.space(Theme.spacingXS, root.s)

                                StyledText {
                                    visible: root.showDetails && devRow.modelData.isSystem && root.formatLaptopDetail(devRow.modelData) !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.formatLaptopDetail(devRow.modelData)
                                    color: root.textSecondary
                                    font.family: card.tokens.fontText
                                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeXSmall, root.s, 0.92)
                                    font.features: ({ "tnum": 1 })
                                    wrapMode: Text.NoWrap
                                }

                                DIcon {
                                    visible: devRow.modelData.charging
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "bolt"
                                    size: card.tokens.iconPx(Theme.iconSizeSmall, root.s, 0.75)
                                    filled: true
                                    color: card.tokens.green
                                }

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: devRow.modelData.percentage + "%"
                                    color: root.textPrimary
                                    font.family: card.tokens.fontRounded
                                    font.weight: Theme.fontWeightBold
                                    font.pixelSize: card.tokens.fontPx(Theme.fontSizeSmall, root.s, 0.96)
                                    font.features: ({ "tnum": 1 })
                                    wrapMode: Text.NoWrap
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: Math.max(Theme.spacingXS, Math.round(Theme.spacingXS * 1.5 * root.s))
                            radius: height / 2
                            color: root.trackColor
                            antialiasing: true

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.max(height, parent.width * (devRow.modelData.percentage / 100))
                                radius: height / 2
                                color: devRow.barColor
                                antialiasing: true

                                Behavior on width {
                                    NumberAnimation {
                                        duration: 380
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
