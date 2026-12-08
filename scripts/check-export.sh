#!/bin/bash
# Exports every valid fixture layout in both formats and checks the scripts with the system tools:
# `zsh -n` for the zsh script and `osacompile` for the AppleScript (macOS only). Used by CI step 9.
#
# Usage: scripts/check-export.sh [path-to-macspace-binary]   (default: .build/release/macspace)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
binary="${1:-$root/.build/release/macspace}"
fixtures="$root/Tests/MacSpaceCoreTests/Fixtures/layouts/valid"
work="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/macspace-export.XXXXXX")"
trap 'rm -rf "$work"' EXIT

if [ ! -x "$binary" ]; then
    echo "error: macspace binary not found or not executable: $binary" >&2
    exit 1
fi

count=0
for file in "$fixtures"/*.json; do
    [ -e "$file" ] || { echo "error: no fixtures in $fixtures" >&2; exit 1; }
    name="$(basename "$file" .json)"
    export MACSPACE_LAYOUTS_DIR="$fixtures"

    script="$work/$name.zsh"
    "$binary" export "$name" --format zsh --output "$script" > /dev/null
    [ -x "$script" ] || { echo "error: $script is not executable" >&2; exit 1; }
    zsh -n "$script"
    echo "zsh -n ok: $name"

    source="$work/$name.applescript"
    "$binary" export "$name" --format applescript --output "$source" > /dev/null
    osacompile -o "$work/$name.scpt" "$source"
    echo "osacompile ok: $name"

    count=$((count + 1))
done

echo "Checked $count fixture layouts."
