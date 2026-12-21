import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleShortcuts"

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
        options: [
            {
                label: "Auto",
                value: "auto"
            },
            {
                label: "Single Tile",
                value: "single"
            },
            {
                label: "2 Stacked",
                value: "stack2"
            },
            {
                label: "2×2 Grid (4)",
                value: "grid4"
            },
            {
                label: "2×4 Grid (8)",
                value: "grid8"
            }
        ]
        defaultValue: "auto"
    }

    StringSetting {
        settingKey: "configPath"
        label: "Shortcuts JSON path"
        description: "Supports ~ expansion. Auto-seeds 4 starter shortcuts if missing."
        placeholder: "~/.config/dms/apple-shortcuts.json"
        defaultValue: ""
    }

    StringSetting {
        settingKey: "groupFilter"
        label: "Group filter"
        description: "Optional. Show only shortcuts matching this \"group\" value."
        placeholder: "Leave blank to show all"
        defaultValue: ""
    }

    DButton {
        text: "Open shortcuts JSON"
        iconName: "open_in_new"
        onClicked: {
            const raw = (root.loadValue("configPath", "") || "").trim();
            const target = Paths.expandTilde(raw || (Paths.strip(Paths.config) + "/apple-shortcuts.json"));
            Quickshell.execDetached(["xdg-open", target]);
        }
    }
}
