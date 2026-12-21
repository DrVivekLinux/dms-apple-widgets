import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "appleScreenTime"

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
                label: "Small",
                value: "small"
            },
            {
                label: "Medium",
                value: "medium"
            },
            {
                label: "Large",
                value: "large"
            }
        ]
        defaultValue: "auto"
    }

    ToggleSetting {
        settingKey: "ignoreEmptyFocus"
        label: "Pause when desktop has no focused window"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showAvgLine"
        label: "Show 7-day average line"
        defaultValue: true
    }

    DButton {
        text: "Reset today's stats"
        iconName: "restart_alt"
        onClicked: {
            const current = parseInt(root.loadValue("resetToken", 0), 10) || 0;
            root.saveValue("resetToken", current + 1);
        }
    }
}
