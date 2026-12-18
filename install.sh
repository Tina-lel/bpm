#!/usr/bin/env bash
#
# bpm installer, yeah
#
# Author: Justus0405
# Date: 18.12.2026
# License: GPLv2

chmod +x "bpm" "completions/bpm"

if command -v sudo >/dev/null 2>&1; then
    sudo cp "bpm" "/usr/local/bin/bpm" || exit 1
else
    doas cp "bpm" "/usr/local/bin/bpm" || exit 1
fi

if command -v sudo >/dev/null 2>&1; then
    sudo cp "completions/bpm" "/usr/share/bash-completion/completions/bpm" || exit 1
else
    doas cp "completions/bpm" "/usr/share/bash-completion/completions/bpm" || exit 1
fi

echo "Done"
