import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleCalendar"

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
        description: "Auto-switches to Month + Up Next when resized wide"
        options: [
            {
                label: "Month",
                value: "month"
            },
            {
                label: "Date",
                value: "date"
            },
            {
                label: "Month + Up Next",
                value: "split"
            }
        ]
        defaultValue: "month"
    }

    ToggleSetting {
        settingKey: "weekStartMonday"
        label: "Start week on Monday"
        defaultValue: false
    }
}
