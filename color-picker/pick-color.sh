#!/usr/bin/env bash
# Pick a screen colour on compositors without ext-image-copy-capture (niri 26.04),
# where hyprpicker fails. Uses slurp (point select) + grim (wlr-screencopy).
# Copies #RRGGBB to the clipboard and shows a notification.
set -euo pipefail
pos=$(slurp -p -b 00000000) || exit 1
hex=$(grim -g "$pos" -t ppm - | tail -c 3 | xxd -p | tr 'a-f' 'A-F')
hex="#$hex"
printf '%s' "$hex" | wl-copy
notify-send -a "Color picker" "$hex" "Copied to clipboard" 2>/dev/null || true
echo "$hex"
