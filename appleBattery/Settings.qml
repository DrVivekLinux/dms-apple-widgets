import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleBattery"

    SelectionSetting {
        settingKey: "appearance"
        label: "Appearance"
        options: [
            {
                label: "Dark",
                value: "dark"
            },
            {
                label: "Light",
                value: "light"
            }
        ]
        defaultValue: "dark"
    }

    SelectionSetting {
        settingKey: "layout"
        label: "Layout"
        description: "Auto switches between 2×2 rings and 4-across rings based on widget width"
        options: [
            {
                label: "Auto",
                value: "auto"
            },
            {
                label: "Rings",
                value: "rings"
            },
            {
                label: "Single Hero",
                value: "hero"
            },
            {
                label: "List",
                value: "list"
            }
        ]
        defaultValue: "auto"
    }

    ToggleSetting {
        settingKey: "showEmptySlots"
        label: "Show empty placeholder rings"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showDetails"
        label: "Show time & wattage details"
        defaultValue: true
    }
}
