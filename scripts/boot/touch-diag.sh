#!/bin/sh
# Raw touch capture + kernel log snapshots from the very first second, so a
# boot in which the touchscreen dies is still analysable after a quick reboot.
OUT=/root/nvt.log
: > $OUT

{
    echo "=== date ==="
    date
    echo "=== input devices ==="
    for d in /sys/class/input/event*/device/name; do
        ev=$(basename "$(dirname "$(dirname "$d")")")
        echo "$ev: $(cat "$d" 2>/dev/null)"
    done
} > /root/touch.txt 2>&1

# probe every NVT-ish input node at the same time (pen + touchscreen)
for d in /sys/class/input/event*/device/name; do
    n=$(cat "$d" 2>/dev/null)
    ev=$(basename "$(dirname "$(dirname "$d")")")
    case "$n" in
        *NVT*|*nvt*)
            /usr/local/bin/tprobe "/dev/input/$ev" 900 \
                > "/root/touch-$ev.txt" 2>&1 &
            echo "probing /dev/input/$ev ($n)" >> /root/touch.txt
            ;;
    esac
done

# snapshot the kernel ring buffer every 5 s for 12 minutes
i=0
while [ $i -lt 144 ]; do
    dmesg 2>/dev/null | grep -a -e "NVT" -e "Power key" -e "drm:" \
        -e "hangcheck" -e "display-controller" | tail -25 >> $OUT
    i=$((i + 1))
    sleep 5
done
sync
