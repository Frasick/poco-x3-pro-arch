#!/bin/sh
# Wrapper around rotation-gnome.py: logs every attempt to a persistent file.

log=/home/user/.local/state/rotation.log
mkdir -p "$(dirname "$log")"

/usr/bin/python3 /usr/local/bin/rotation-gnome.py "$@" >> "$log" 2>&1
rc=$?

echo "$(date '+%F %T') gnome rotation $* rc=$rc" >> "$log"
exit $rc
