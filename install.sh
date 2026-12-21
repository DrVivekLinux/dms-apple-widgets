#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DMS_PLUGINS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins"

mkdir -p "${DMS_PLUGINS_DIR}"

if [ "$#" -gt 0 ]; then
    targets=("$@")
else
    targets=()
    for dir in "${ROOT_DIR}"/apple*/; do
        [ -d "${dir}" ] || continue
        [ -f "${dir}/plugin.json" ] || continue
        targets+=("$(basename "${dir}")")
    done
fi

installed=()
for plugin_id in "${targets[@]}"; do
    src="${ROOT_DIR}/${plugin_id}"
    if [ ! -d "${src}" ] || [ ! -f "${src}/plugin.json" ]; then
        echo "Error: plugin '${plugin_id}' not found at ${src}" >&2
        exit 1
    fi
    dst="${DMS_PLUGINS_DIR}/${plugin_id}"
    rm -rf "${dst}"
    cp -rL "${src}" "${dst}"
    echo "Installed ${plugin_id} -> ${dst}"
    installed+=("${plugin_id}")
done

echo ""
echo "Installed ${#installed[@]} plugin(s): ${installed[*]:-none}"
echo "Run the following to load newly installed widgets in DMS:"
echo "  dms restart"
echo "Then enable/place them via Settings -> Desktop Widgets."
