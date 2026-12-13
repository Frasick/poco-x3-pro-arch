#!/bin/sh
# One-shot boot diagnostics: zram + bluetooth (+ a few rescue attempts for BT).
# Writes plain text to /root/boot-diag.log, readable from the Android side.
# Temporary - drop boot-diag.service once everything is verified.

LOG=/root/boot-diag.log
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH

state=/home/user/.local/state

# Does the kernel BT core see a controller? (mgmt index list, not sysfs)
bt_index() {
    timeout 15 btmgmt info 2>&1 | grep -q '^ *hci[0-9]' && return 0
    return 1
}

bt_report() {
    echo "--- btmgmt info ---"
    timeout 15 btmgmt info 2>&1
    echo "--- bluetoothctl list ---"
    timeout 10 bluetoothctl list 2>&1
    echo "--- bluetoothctl show ---"
    timeout 10 bluetoothctl show 2>&1
    echo "--- bt-set-address.log ---"
    tail -n 60 /root/bt-set.log 2>&1
    echo "--- bt-set-address.service ---"
    systemctl is-active bt-set-address.service 2>&1
    systemctl show -p Result bt-set-address.service 2>&1
    echo "--- hci0 files ---"
    ls -la /sys/class/bluetooth/hci0/ 2>&1
    echo "--- dmesg bt tail ---"
    dmesg 2>/dev/null | grep -iE "hci|qca|btqca|serdev|serial0|bluetooth" | tail -n 25
}

step() {
    echo
    echo ">>> STEP: $*"
    if bt_index; then
        echo ">>> controller present BEFORE this step"
        return 1
    fi
    return 0
}

result() {
    if bt_index; then
        echo ">>> RESULT: CONTROLLER FOUND after $1"
        FOUND="$1"
    else
        echo ">>> RESULT: still no controller after $1"
    fi
}

FOUND=""

{
    echo "===== $(date '+%F %T') boot-diag ====="
    echo "--- uname ---"
    uname -a 2>&1

    echo "--- free -m ---"
    free -m 2>&1
    echo "--- swapon ---"
    swapon --show 2>&1
    echo "--- zramctl ---"
    zramctl 2>&1
    echo "--- sysctl vm ---"
    sysctl vm.swappiness vm.page-cluster 2>&1

    echo
    echo "=== BLUETOOTH: initial state ==="
    echo "--- rfkill ---"
    rfkill list 2>&1
    echo "--- hci devices (symlinks) ---"
    ls -l /sys/class/bluetooth/ 2>&1
    echo "--- hci0 symlink target ---"
    hci=$(readlink -f /sys/class/bluetooth/hci0 2>/dev/null)
    echo "target=$hci"
    ls -la "$hci/" 2>&1
    echo "--- hci0 uevent ---"
    cat /sys/class/bluetooth/hci0/uevent 2>&1
    echo "--- hci0 attributes ---"
    for f in address name bus type hci_version manufacturer; do
        printf '%s: ' "$f"
        cat "/sys/class/bluetooth/hci0/$f" 2>&1
    done
    echo "--- serdev drivers ---"
    ls -l /sys/bus/serdev/drivers/ 2>&1
    echo "--- serdev devices ---"
    ls -l /sys/bus/serdev/devices/ 2>&1
    echo "--- modules ---"
    lsmod 2>/dev/null | grep -iE "bluetooth|hci|btqca|serdev|qca" 2>&1
    echo "--- module params hci_uart ---"
    for f in /sys/module/hci_uart/parameters/*; do
        printf '%s=' "$(basename "$f")"
        cat "$f" 2>&1
    done
    echo "--- kernel BT config ---"
    zcat /proc/config.gz 2>/dev/null | grep -iE "CONFIG_BT|CONFIG_SERDEV|CONFIG_SERIAL_MSM" 2>&1
    echo "--- bt firmware files ---"
    ls -l /lib/firmware/qca/crbtfw21.tlv /lib/firmware/qca/crnv21.bin /lib/firmware/qca/crnv21.b47 2>&1
    md5sum /lib/firmware/qca/crbtfw21.tlv /lib/firmware/qca/crnv21.bin 2>&1
    echo "(vendor: 3cc98802effa189bcaa2793e6dcf3ad2 crbtfw21.tlv, e2489653ca9d5fa8896509b615444536 crnv21.b47)"
    echo "--- firmware load errors ---"
    dmesg 2>/dev/null | grep -iE "firmware|Direct firmware" 2>&1 | tail -n 15
    echo "--- full dmesg bt ---"
    dmesg 2>/dev/null | grep -iE "hci|qca|btqca|serdev|serial0|bluetooth" 2>&1

    echo
    echo "--- initial report ---"
    bt_report
    if bt_index; then
        echo ">>> controller is there at boot, nothing to rescue"
        FOUND="boot"
    fi

    # ---- rescue ladder -------------------------------------------------
    if [ -z "$FOUND" ]; then
        step "1) set the public BD address (bt-set-address.py, mgmt)"
        timeout 120 /usr/local/bin/bt-set-address.py AA:BB:CC:DD:EE:FF 2>&1
        sleep 2
        result "bt-set-address.py"
    fi

    if [ -z "$FOUND" ]; then
        step "2) bring hci0 up (lets the kernel finish HCI setup)"
        if [ -n "$(ls /sys/class/bluetooth/ 2>/dev/null)" ]; then
            timeout 20 /usr/local/bin/hci-up.py 0 2>&1
            sleep 3
            result "hci0 up"
        else
            echo "no hci node at all"
        fi
    fi

    if [ -z "$FOUND" ]; then
        step "3) re-bind the serdev device"
        for d in /sys/bus/serdev/drivers/*; do
            [ -L "$d/serial0-0" ] || continue
            echo "driver=$(basename "$d")"
            echo serial0-0 > "$d/unbind" 2>&1
            sleep 2
            echo serial0-0 > "$d/bind" 2>&1
            sleep 6
        done
        result "serdev re-bind"
    fi

    if [ -z "$FOUND" ]; then
        step "4) reload hci_uart"
        modprobe -r hci_uart 2>&1
        sleep 2
        modprobe hci_uart 2>&1
        sleep 8
        result "hci_uart reload"
    fi

    if [ -z "$FOUND" ]; then
        step "5) restart bluetoothd"
        systemctl restart bluetooth.service 2>&1
        sleep 3
        result "bluetoothd restart"
    fi

    echo
    echo "=== BLUETOOTH: final report ==="
    bt_report
    echo ">>> FOUND=$FOUND"

    echo "--- bluetoothd debug run (6s, see /root/bluetoothd-debug.log) ---"
    systemctl stop bluetooth.service 2>&1
    timeout 6 /usr/lib/bluetooth/bluetoothd -n -d > /root/bluetoothd-debug.log 2>&1
    echo "bluetoothd debug rc=$?"
    systemctl start bluetooth.service 2>&1
    sleep 2
    systemctl is-active bluetooth.service 2>&1

    echo
    echo "--- dmesg errors ---"
    dmesg 2>/dev/null | grep -iE "error|fail|timeout|fault" | tail -n 40

    echo "--- previous boot: GNOME launcher log ---"
    tail -n 120 "$state/gnome-launch.log" 2>&1
    echo "--- previous boot: gnome-session output ---"
    tail -n 40 "$state/gnome-session.out" 2>&1
    echo "--- previous boot: gnome-shell output ---"
    tail -n 60 "$state/gnome-shell.log" 2>&1
    echo "--- previous boot: power key log ---"
    tail -n 40 "$state/power-key.log" 2>&1
    echo "--- previous boot: rotation log ---"
    tail -n 20 "$state/rotation.log" 2>&1

    echo "===== end ====="
} > "$LOG" 2>&1
