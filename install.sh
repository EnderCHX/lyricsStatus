#!/usr/bin/env bash
# Install only the plugin runtime. Accept a staging directory for packaging and tests.
set -euo pipefail
shopt -s globstar nullglob

target=${1:-${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins/lyricsStatus}
source_dir=$(cd "$(dirname "$0")" && pwd)
for file in "$source_dir"/qml/**/*.{qml,js}; do
    install -Dm644 "$file" "$target/${file#"$source_dir"/}"
done
install -Dm644 -t "$target" "$source_dir"/{plugin.json,LyricsStatus.qml,LyricsStatusSettings.qml,README.md}
