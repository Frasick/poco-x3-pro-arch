#!/bin/sh
# Cycle the screen rotation: 0 -> 90 -> 180 -> 270 -> 0.
# Works on the running Plasma/KWin Wayland session (kscreen-doctor talks to KWin).
OUT=DSI-1

cur=$(kscreen-doctor -o 2>/dev/null | awk -v o="$OUT" '
    /^Output:/ { want = ($3 == o) }
    want && /Rotation:/ { print $2 }
' | head -1)

case "$cur" in
    1) next=right ;;        # 0   -> 90
    2) next=inverted ;;     # 90  -> 180
    4) next=left ;;         # 180 -> 270
    *) next=normal ;;       # 270 -> 0
esac

kscreen-doctor "output.$OUT.rotation.$next" >/dev/null 2>&1
echo "rotation $cur -> $next" > /dev/kmsg
