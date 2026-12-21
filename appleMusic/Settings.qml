import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleMusic"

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

    ToggleSetting {
        settingKey: "artworkBackdrop"
        label: "Blurred album art backdrop"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showProgress"
        label: "Show progress bar"
        defaultValue: true
    }

    SelectionSetting {
        settingKey: "idleStyle"
        label: "Idle card style"
        options: [
            {
                label: "Apple Pink",
                value: "pink"
            },
            {
                label: "Dark",
                value: "dark"
            }
        ]
        defaultValue: "pink"
    }

    ToggleSetting {
        settingKey: "hideWhenIdle"
        label: "Hide when nothing is playing"
        defaultValue: false
    }
}
