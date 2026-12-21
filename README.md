# DMS Apple Widgets

A suite of **10 static-styled macOS Sonoma/Sequoia desktop widgets** for **Dux Modular Shell (DMS) 2.2+**, designed to work across all Wayland compositors supported by DMS (**Niri**, **Hyprland**, **MangoWC**, **Sway**, **labwc**, and **Scroll**).

![DMS Apple Widgets Hero](screenshots/hero.png)

> **Self-contained & compositor-agnostic:** Every widget ships its own `AppleTokens.qml` and `AppleCard.qml` (no relative symlinks, no dynamic `Theme` dependency). Apple fonts are **not** bundled and fall back cleanly to `Inter` or your system sans-serif font.

---

## Widgets

| Plugin ID | Widget | Default Size | Highlights |
|---|---|---|---|
| `appleClock` | **Apple Clock** | `180×180` | Analog dial, 60 radial ticks, `Dark`/`Classic`/`Light`, optional second hand & city label |
| `appleCalendar` | **Apple Calendar** | `180×180` | Responsive `Month`, `Date`, and `Month + Up Next` layouts with local JSON events |
| `appleBattery` | **Apple Battery** | `180×180` | GPU-vector rings (`2×2`, `4-across`, `Hero`, `List`), laptop + UPower/Bluetooth peripherals |
| `appleMusic` | **Apple Music** | `340×170` | MPRIS Now Playing, `MultiEffect` blurred album art backdrop, seek bar, player switcher |
| `appleNotes` | **Apple Notes** | `340×180` | Inline Markdown editor (`Single Note` & `Folder List`), ruled lines, `+` create & two-tap delete |
| `appleReminders` | **Apple Reminders** | `340×180` | `.json` & `.md` checklists, inline quick-add, `750ms` undo grace period, overdue highlight |
| `applePhotos` | **Apple Photos** | `180×180` | Dual-buffer crossfade slideshow or single photo, shuffle, hover chevrons, double-click open |
| `appleShortcuts` | **Apple Shortcuts** | `340×170` | Vibrant gradient launcher tiles (`1`, `2`, `4`, `8`), group filter, auto-seeded JSON config |
| `appleWeather` | **Apple Weather** | `340×170` | `WeatherService` sky gradients, `Small`/`Medium (Hourly)`/`Large (5-Day)` range bars |
| `appleScreenTime` | **Apple Screen Time** | `340×170` | Wayland `ToplevelManager` tracking, 24-hour stacked chart, 7-day average, app rankings |

---

## Installation

### Option 1: Custom DMS Registry (Recommended)

```bash
dms registry add apple-widgets https://github.com/DrVivekLinux/dms-apple-widgets.git
dms restart
```

Then install any widgets you want from **Settings → Plugins** (or via `dms plugins install`).

### Option 2: Manual Install Script

```bash
git clone https://github.com/DrVivekLinux/dms-apple-widgets.git
cd dms-apple-widgets

# Install all 10 widgets:
./install.sh

# Or install specific widgets only:
./install.sh appleClock appleCalendar appleWeather

# Restart DMS so newly added plugins are discovered:
dms restart
```

After restarting DMS, open **Settings → Desktop Widgets** to place and configure each widget.

### Local Development

```bash
# Sync shared/ into each plugin dir and symlink plugins into ~/.config/dms/plugins/
./link.sh
dms ipc call plugins reload <pluginId>
```

When editing `shared/AppleTokens.qml` or `shared/AppleCard.qml`, run `./sync-shared.sh` (automatically called by `./link.sh`) so all 10 plugin directories stay self-contained.

---

## Optional: SF Pro Fonts

This repository does **not** redistribute Apple fonts. If `SF Pro Display`, `SF Pro Text`, or `SF Pro Rounded` are not installed, widgets automatically fall back to `Inter` (if present) or your system `sans-serif` font.

- **Arch Linux (AUR):**
  ```bash
  paru -S otf-apple-sf-pro
  fc-cache -fv
  ```
- **Fedora:** download Apple's official SF Pro package from [developer.apple.com/fonts](https://developer.apple.com/fonts/), extract `.otf`/`.ttf` files (e.g. with `7z`) into `~/.local/share/fonts/SFPro/`, then run `fc-cache -fv`.
- **Debian / Ubuntu:** download from [developer.apple.com/fonts](https://developer.apple.com/fonts/), extract `.otf`/`.ttf` files into `~/.local/share/fonts/SFPro/`, then run `fc-cache -fv`.

Verify with:
```bash
fc-list | grep -i "SF Pro"
```

---

## Data & Configuration Files

All paths support `~` expansion and can be overridden per widget instance in **Settings → Desktop Widgets**:

| Widget | Default File / Directory | Notes |
|---|---|---|
| `appleCalendar` | `~/.config/dms/apple-calendar-events.json` | Optional array: `[{"date":"YYYY-MM-DD","time":"10:00","title":"...","color":"#0A84FF"}]` |
| `appleNotes` | `~/.config/dms/apple-notes/` | Default single note: `QuickNote.md`; folder mode scans `.md` and `.txt` |
| `appleReminders` | `~/.config/dms/apple-reminders.json` | Supports `.json` (`[{id,title,done,due}]`) or `.md` (`- [ ]` / `- [x]`) |
| `appleShortcuts` | `~/.config/dms/apple-shortcuts.json` | Auto-seeded with 4 compositor-agnostic starter shortcuts (`dms screenshot`, `wpctl`, `dms ipc call lock lock`, `dms restart`) |
| `appleScreenTime` | `~/.local/state/dms/apple-screentime.json` | Rolling 7-day history; flushed every 60s, on lock, and on exit |

---

## License

MIT — see [LICENSE](LICENSE).
