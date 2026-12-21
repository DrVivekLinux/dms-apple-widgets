import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleWeather"

    SelectionSetting {
        settingKey: "cardStyle"
        label: "Card Style"
        options: [
            {
                label: "Apple Sky Gradient",
                value: "sky"
            },
            {
                label: "Frosted Dark",
                value: "frosted-dark"
            },
            {
                label: "Frosted Light",
                value: "frosted-light"
            }
        ]
        defaultValue: "sky"
    }

    SelectionSetting {
        settingKey: "layout"
        label: "Layout"
        options: [
            {
                label: "Auto",
                value: "auto"
            },
            {
                label: "Small",
                value: "small"
            },
            {
                label: "Medium (Hourly)",
                value: "medium"
            },
            {
                label: "Large (5-Day)",
                value: "large"
            }
        ]
        defaultValue: "auto"
    }

    SelectionSetting {
        settingKey: "unit"
        label: "Temperature Unit"
        options: [
            {
                label: "Auto (DMS)",
                value: "auto"
            },
            {
                label: "Celsius (°C)",
                value: "c"
            },
            {
                label: "Fahrenheit (°F)",
                value: "f"
            }
        ]
        defaultValue: "auto"
    }

    ToggleSetting {
        settingKey: "showLocationArrow"
        label: "Show location arrow"
        defaultValue: true
    }
}
