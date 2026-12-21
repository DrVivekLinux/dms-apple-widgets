#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DMS_PLUGINS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins"

# Keep plugin folders self-contained so local testing mirrors published files
"${ROOT_DIR}/sync-shared.sh"

mkdir -p "${DMS_PLUGINS_DIR}"

linked_plugins=()
for dir in "${ROOT_DIR}"/apple*/; do
    [ -d "${dir}" ] || continue
    plugin_id="$(basename "${dir}")"
    [ -f "${dir}/plugin.json" ] || continue

    plugin_link="${DMS_PLUGINS_DIR}/${plugin_id}"
    ln -sfn "${dir%/}" "${plugin_link}"
    echo "Linked plugin: ${plugin_link} -> ${dir%/}"
    linked_plugins+=("${plugin_id}")
done

echo ""
echo "Done. Linked ${#linked_plugins[@]} plugin(s): ${linked_plugins[*]:-none}"
echo "Next steps:"
echo "  dms restart"
echo "  dms ipc call plugins list"
for id in "${linked_plugins[@]}"; do
    echo "  dms ipc call plugins reload ${id}"
done
