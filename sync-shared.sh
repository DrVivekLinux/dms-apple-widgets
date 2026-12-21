#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED_DIR="${ROOT_DIR}/shared"

SHARED_FILES=(
    "AppleTokens.qml"
    "AppleCard.qml"
)

synced=0
for dir in "${ROOT_DIR}"/apple*/; do
    [ -d "${dir}" ] || continue
    [ -f "${dir}/plugin.json" ] || continue
    plugin_id="$(basename "${dir}")"

    for file in "${SHARED_FILES[@]}"; do
        src="${SHARED_DIR}/${file}"
        dst="${dir}${file}"
        [ -f "${src}" ] || { echo "Missing shared file: ${src}" >&2; exit 1; }
        # Replace any symlink with a real self-contained copy
        if [ -L "${dst}" ]; then
            rm -f "${dst}"
        fi
        cp -f "${src}" "${dst}"
    done
    echo "Synced shared files into ${plugin_id}/"
    synced=$((synced + 1))
done

echo "Done. Synced real shared files into ${synced} plugin(s)."
