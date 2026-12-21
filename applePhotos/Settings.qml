import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "applePhotos"

    SelectionSetting {
        settingKey: "mode"
        label: "Mode"
        options: [
            {
                label: "Slideshow Folder",
                value: "folder"
            },
            {
                label: "Single Photo",
                value: "single"
            }
        ]
        defaultValue: "folder"
    }

    StringSetting {
        settingKey: "folderPath"
        label: "Photos folder path"
        description: "Scans .jpg, .jpeg, .png, .webp, and .avif up to 2 levels deep."
        placeholder: "~/Pictures"
        defaultValue: "~/Pictures"
    }

    StringSetting {
        settingKey: "imagePath"
        label: "Single photo path"
        description: "Used when Mode is set to Single Photo."
        placeholder: "~/Pictures/photo.jpg"
        defaultValue: ""
    }

    SelectionSetting {
        settingKey: "intervalMinutes"
        label: "Rotation interval"
        options: [
            {
                label: "Manual",
                value: "0"
            },
            {
                label: "1 min",
                value: "1"
            },
            {
                label: "5 min",
                value: "5"
            },
            {
                label: "15 min",
                value: "15"
            },
            {
                label: "1 hour",
                value: "60"
            }
        ]
        defaultValue: "15"
    }

    ToggleSetting {
        settingKey: "shuffle"
        label: "Shuffle order"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showCaption"
        label: "Show title overlay"
        defaultValue: true
    }

    StringSetting {
        settingKey: "customTitle"
        label: "Custom overlay title"
        description: "Optional. Leave blank to use the folder/filename."
        placeholder: "Featured Photo"
        defaultValue: ""
    }
}
