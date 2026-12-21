import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleClock"

    SelectionSetting {
        settingKey: "appearance"
        label: "Appearance"
        options: [
            {
                label: "Dark",
                value: "dark"
            },
            {
                label: "Classic",
                value: "classic"
            },
            {
                label: "Light",
                value: "light"
            }
        ]
        defaultValue: "dark"
    }

    ToggleSetting {
        settingKey: "showSeconds"
        label: "Show second hand"
        defaultValue: true
    }

    StringSetting {
        settingKey: "dialLabel"
        label: "Dial label"
        description: "Optional short label shown below 12 (e.g., SURAT or IST)"
        placeholder: "Leave blank to hide"
        defaultValue: ""
    }
}
