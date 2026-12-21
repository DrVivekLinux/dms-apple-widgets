import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleNotes"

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
        settingKey: "mode"
        label: "Mode"
        options: [
            {
                label: "Single Note",
                value: "note"
            },
            {
                label: "Folder List",
                value: "folder"
            }
        ]
        defaultValue: "note"
    }

    StringSetting {
        settingKey: "notePath"
        label: "Note file path"
        description: "Used in Single Note mode. Supports ~ and any local .md or .txt file."
        placeholder: "~/.config/dms/apple-notes/QuickNote.md"
        defaultValue: ""
    }

    StringSetting {
        settingKey: "folderPath"
        label: "Notes folder path"
        description: "Used in Folder List mode. Supports ~."
        placeholder: "~/.config/dms/apple-notes"
        defaultValue: ""
    }

    ToggleSetting {
        settingKey: "showRuledLines"
        label: "Show ruled lines"
        defaultValue: false
    }
}
