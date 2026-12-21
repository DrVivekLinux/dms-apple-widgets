import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleReminders"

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

    StringSetting {
        settingKey: "listTitle"
        label: "List title"
        description: "Allows multiple instances pointing at separate files/lists"
        placeholder: "Reminders"
        defaultValue: "Reminders"
    }

    SelectionSetting {
        settingKey: "accentColor"
        label: "Accent color"
        options: [
            {
                label: "Blue",
                value: "blue"
            },
            {
                label: "Orange",
                value: "orange"
            },
            {
                label: "Red",
                value: "red"
            },
            {
                label: "Green",
                value: "green"
            },
            {
                label: "Purple",
                value: "purple"
            }
        ]
        defaultValue: "blue"
    }

    StringSetting {
        settingKey: "filePath"
        label: "Storage file path"
        description: "Supports .json or .md checklist files (~ expanded)"
        placeholder: "~/.config/dms/apple-reminders.json"
        defaultValue: ""
    }

    ToggleSetting {
        settingKey: "showCompleted"
        label: "Show completed items"
        defaultValue: false
    }

    ToggleSetting {
        settingKey: "showAddButton"
        label: "Show quick-add (+) button"
        defaultValue: true
    }
}
