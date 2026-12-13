#!/bin/sh
# At session start: portrait + the scale we want (2.5 = same physical size as
# before). Mutter needs a moment before DisplayConfig accepts requests.

i=0
while [ "$i" -lt 20 ]; do
    if /usr/local/bin/rotation-gnome.sh portrait --scale 2.5; then
        exit 0
    fi
    i=$((i + 1))
    sleep 2
done

exit 1
