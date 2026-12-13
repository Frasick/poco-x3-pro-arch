#!/bin/sh
# One-shot session diagnostics for the GNOME session.
# Writes /home/user/session-diag.log, readable from the Android side.

log=/home/user/session-diag.log
PATH=/usr/local/bin:/usr/bin:/bin
export PATH

sleep 25

{
    echo "===== $(date '+%F %T') gnome session-diag ====="
    echo "--- id"
    id 2>&1
    echo "--- env"
    echo "WAYLAND_DISPLAY=$WAYLAND_DISPLAY"
    echo "XDG_CURRENT_DESKTOP=$XDG_CURRENT_DESKTOP"
    echo "XDG_SESSION_TYPE=$XDG_SESSION_TYPE"
    echo "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS"
    echo "--- processes"
    ps -o pid,comm,args -C gnome-shell,gnome-session,mutter,wireplumber,pipewire 2>&1 | head -20
    echo "--- display state"
    /usr/local/bin/rotation-gnome.sh show 2>&1
    echo "--- failed user units"
    systemctl --user list-units --failed --no-pager 2>&1 | head -20
    echo "--- failed system units"
    systemctl list-units --failed --no-pager 2>&1 | head -20
    echo "--- audio (wpctl)"
    wpctl status 2>&1 | head -20
    echo "--- bluez objects"
    dbus-send --system --print-reply --dest=org.bluez / \
        org.freedesktop.DBus.ObjectManager.GetManagedObjects 2>&1 | grep -oE 'object path "[^"]+"' | sort
    echo "--- bluetoothctl list"
    bluetoothctl list 2>&1 | head -6
    echo "--- bluetoothctl show"
    bluetoothctl show 2>&1 | head -18
    echo "--- hci / rfkill"
    ls -l /sys/class/bluetooth 2>&1
    rfkill list 2>&1
    echo "--- free / zram"
    free -m 2>&1
    zramctl 2>&1
    echo "===== end ====="
} > "$log" 2>&1
