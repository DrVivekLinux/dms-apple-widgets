<div align="center">

# DMS Apple Widgets

**10 Apple-styled macOS Sonoma/Sequoia desktop widgets for Dux Modular Shell (DMS 2.2+)**

[![Official Registry](https://img.shields.io/badge/DMS_Registry-merged-30D158?style=flat-square)](https://github.com/duxlabs-dev/dux-plugin-registry)
[![Release](https://img.shields.io/badge/release-v1.1.0-0A84FF?style=flat-square)](https://github.com/DrVivekLinux/dms-apple-widgets/releases/tag/v1.1.0)
[![DMS](https://img.shields.io/badge/DMS-%3E%3D%202.2.0-30D158?style=flat-square)](https://github.com/duxlabs-dev/dux-shell)
[![Compositors](https://img.shields.io/badge/Wayland-Niri%20%C2%B7%20Hyprland%20%C2%B7%20MangoWC%20%C2%B7%20Sway-5AC8FA?style=flat-square)](#widgets)
[![License](https://img.shields.io/badge/license-MIT-FF9F0A?style=flat-square)](LICENSE)
[![Stars](https://img.shields.io/github/stars/DrVivekLinux/dms-apple-widgets?style=flat-square&color=FFD60A)](https://github.com/DrVivekLinux/dms-apple-widgets/stargazers)

</div>

![DMS Apple Widgets Hero](screenshots/hero.png)

> Self-contained, compositor-agnostic Qt6/QML desktop widgets for **Niri**, **Hyprland**, **MangoWC**, **Sway**, **labwc**, and **Scroll**. Built natively on DMS `Theme.*` tokens and `qs.DCommon.Widgets` (`StyledText`, `DListView`, `DTextEdit`, `DTextField`), with zero external polling dependencies and zero symlinks inside plugin folders.

---

## Install

### Official DMS Plugin Browser (Recommended)

1. Open **DMS Settings → Plugins → Browse**.
2. Search for **`Apple`** (or an individual widget name such as `Apple Clock`, `Apple Weather`, `Apple Screen Time`).
3. Click **Install**, then run `dms restart` if prompted.
4. Enable and arrange widgets in **Settings → Desktop Widgets**.

Or install directly from the official registry via CLI:

```bash
# Install an individual widget
dms plugins install appleClock

# Or install all 10 widgets
for id in appleClock appleCalendar appleBattery appleMusic appleNotes appleReminders applePhotos appleShortcuts appleWeather appleScreenTime; do
  dms plugins install "$id"
done
dms restart
```

<details>
<summary><b>Manual / Custom Registry / Dev Install</b></summary>

```bash
# Manual install from source (all 10 widgets, or pass specific IDs)
git clone https://github.com/DrVivekLinux/dms-apple-widgets.git
cd dms-apple-widgets
./install.sh
dms restart

# Or install selected widgets only
./install.sh appleClock appleCalendar appleWeather

# Custom registry (no longer needed now that the suite is in the official registry)
dms registry add apple-widgets https://github.com/DrVivekLinux/dms-apple-widgets.git

# Local development (syncs shared/ copies first, then symlinks into ~/.config/dms/plugins/)
./link.sh
```

</details>

---

## Widgets

| Widget | Sizes | Key Features | Data Source |
|---|---|---|---|
| **Apple Clock** (`appleClock`) | Small (`180×180`) | Analog dial, 60 radial ticks, `Dark`/`Classic`/`Light`, optional second hand & city label | `SystemClock` + `SessionService` |
| **Apple Calendar** (`appleCalendar`) | Small / Medium (`180×180`) | `Month`, `Date`, and `Month + Up Next` layouts, Sun/Mon toggle, event dots | `CalendarService` + optional JSON |
| **Apple Battery** (`appleBattery`) | Small / Medium (`180×180`) | Vector rings (`2×2`, `4-across`, `Hero`, `List`), charging bolts, time & wattage | `BatteryService` + `BluetoothService` |
| **Apple Music** (`appleMusic`) | Small / Medium (`340×170`) | Blurred album art backdrop, seek bar, transport controls, multi-player switcher | `MprisController` |
| **Apple Notes** (`appleNotes`) | Any (`340×180`) | Plain-text `.md`/`.txt` editor (`DTextEdit`), `Folder List` (`DListView`), ruled lines, trash delete | `FolderListModel` + `FileView` |
| **Apple Reminders** (`appleReminders`) | Any (`340×180`) | Checklists (`DListView`), inline quick-add (`DTextField`), `750ms` undo grace period, overdue highlight | `FileView` (`.json` / `.md`) |
| **Apple Photos** (`applePhotos`) | Any (`180×180`) | Dual-buffer crossfade slideshow or single photo, shuffle, hover chevrons | `FolderListModel` + local images |
| **Apple Shortcuts** (`appleShortcuts`) | Small / Medium / Large (`340×170`) | Theme-derived gradient tiles (`1`, `2`, `4`, `8`), group filter, status flash | `FileView` JSON + `Proc` |
| **Apple Weather** (`appleWeather`) | Small / Medium / Large (`340×170`) | Dynamic sky gradients, 6-hour strip, 5-day forecast with gradient range bars | `WeatherService` |
| **Apple Screen Time** (`appleScreenTime`) | Small / Medium / Large (`340×170`) | 24-hour stacked category chart, 7-day average delta, ranked app usage | `ToplevelManager` + `SessionService` |

### Gallery

<div align="center">

| Clock | Calendar | Battery | Photos |
| :---: | :---: | :---: | :---: |
| ![Apple Clock](screenshots/appleClock.png) | ![Apple Calendar](screenshots/appleCalendar.png) | ![Apple Battery](screenshots/appleBattery.png) | ![Apple Photos](screenshots/applePhotos.png) |

| Music | Weather | Shortcuts |
| :---: | :---: | :---: |
| ![Apple Music](screenshots/appleMusic.png) | ![Apple Weather](screenshots/appleWeather.png) | ![Apple Shortcuts](screenshots/appleShortcuts.png) |

| Notes | Reminders | Screen Time |
| :---: | :---: | :---: |
| ![Apple Notes](screenshots/appleNotes.png) | ![Apple Reminders](screenshots/appleReminders.png) | ![Apple Screen Time](screenshots/appleScreenTime.png) |

</div>

---

<details>
<summary><b>Configuration Paths & Customization</b></summary>

All paths support `~` expansion and can be overridden per widget instance in **Settings → Desktop Widgets**:

| Widget | Default File / Directory | Format / Notes |
|---|---|---|
| `appleCalendar` | `~/.config/dms/apple-calendar-events.json` | Optional custom events merged with DMS `CalendarService`: `[{"date":"YYYY-MM-DD","time":"10:00","title":"...","color":"#0A84FF"}]` |
| `appleNotes` | `~/.config/dms/apple-notes/` | Default note: `QuickNote.md`; folder mode watches `.md` and `.txt` via `FolderListModel` |
| `appleReminders` | `~/.config/dms/apple-reminders.json` | Supports `.json` (`[{id,title,done,due}]`) or `.md` (`- [ ]` / `- [x]`) |
| `appleShortcuts` | `~/.config/dms/apple-shortcuts.json` | Auto-seeded with `dms screenshot`, `dms ipc call audio mute`, `dms ipc call lock lock`, and `dms restart` |
| `appleScreenTime` | `$XDG_STATE_HOME/dms/apple-screentime.json` | Uses `Paths.state` (defaults to `~/.local/state/dms/apple-screentime.json`); rolling 7-day history flushed every 60s, on lock, and on exit |

</details>

<details>
<summary><b>Optional: Install SF Pro Fonts</b></summary>

All widgets inherit your configured DMS **`Theme.fontFamily`**. This repository does **not** bundle or redistribute Apple font files. If you want authentic macOS typography, install SF Pro and select it as your font in DMS Settings:

- **Arch Linux (AUR):**
  ```bash
  paru -S otf-apple-sf-pro
  fc-cache -fv
  ```
- **Fedora / Debian / Ubuntu:** Download Apple's official SF Pro package from [developer.apple.com/fonts](https://developer.apple.com/fonts/), extract the `.otf`/`.ttf` files (e.g. with `7z`) into `~/.local/share/fonts/SFPro/`, then run `fc-cache -fv`.

Verify with: `fc-list | grep -i "SF Pro"`

</details>

<details>
<summary><b>Optional: Compositor Background Blur Hint</b></summary>

Every widget surface uses the Wayland layer namespace matching **`^dms:desktop-widget:apple.*`**.

For frosted glass behind translucent cards, enable blur for that namespace in your compositor config. For example, on **Niri**:

```kdl
layer-rule {
    match namespace="^dms:desktop-widget:apple.*"
    blur true
}
```

*(Other compositors supporting `wlr-layer-shell` blur rules can match the same regex namespace.)*

</details>

---

## Credits & Transparency

Built for **`dux-qt-runtime` (DMS 2.2+)** by [DrVivekLinux](https://github.com/DrVivekLinux), developed with AI-assisted QML tooling. Licensed under the [MIT License](LICENSE).
