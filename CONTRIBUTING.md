# Contributing

Thanks for contributing to **DMS Apple Widgets**!

## Shared Files Workflow

Every `apple*/` folder is **self-contained** (no symlinks inside plugin directories) so DMS can install individual plugins directly from GitHub.

- **Never edit** `apple*/AppleTokens.qml` or `apple*/AppleCard.qml` directly.
- Edit the canonical sources in `shared/AppleTokens.qml` or `shared/AppleCard.qml`.
- Run `./sync-shared.sh` to copy real files into all `apple*/` directories before committing.
- For local testing, run `./link.sh` (it automatically runs `./sync-shared.sh` first and symlinks plugin folders into `~/.config/dms/plugins/`).

## Before Opening a PR

- Validate modified `plugin.json` files and keep `"requires_dms": ">=2.2.0"`.
- Run `/usr/lib/qt6/bin/qmllint` on changed QML files and test with `dms ipc call plugins reload <pluginId>`.
- Keep styling static and compositor-agnostic (do not rely on dynamic `Theme` colors or compositor-only commands).
