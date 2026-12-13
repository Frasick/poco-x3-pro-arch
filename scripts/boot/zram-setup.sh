#!/bin/sh
# zram swap for vayu (zstd)
set -eu

DEV=/dev/zram0
SIZE="${ZRAM_SIZE:-5G}"

stop_zram() {
    swapoff "$DEV" 2>/dev/null || true
    if [ -e /sys/block/zram0/reset ]; then
        echo 1 > /sys/block/zram0/reset 2>/dev/null || true
    fi
}

case "${1:-start}" in
    stop)
        stop_zram
        exit 0
        ;;
esac

modprobe zram

# clean state from a previous start
stop_zram

# comp_algorithm must be set while the device size is 0
if grep -qw zstd /sys/block/zram0/comp_algorithm 2>/dev/null; then
    echo zstd > /sys/block/zram0/comp_algorithm
fi

# wait for udev/devtmpfs to create the node
i=0
while [ ! -b "$DEV" ] && [ "$i" -lt 50 ]; do
    i=$((i + 1))
    sleep 0.1
done
[ -b "$DEV" ] || { echo "zram: $DEV not found" >&2; exit 1; }

echo "$SIZE" > /sys/block/zram0/disksize
mkswap "$DEV" >/dev/null
swapon -p 100 "$DEV"

echo "zram: $(zramctl --output NAME,ALGORITHM,DISKSIZE,DATA,COMPR --bytes 2>/dev/null | tail -n 1)"
