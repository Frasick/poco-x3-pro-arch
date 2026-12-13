#!/bin/sh
# Wifi/modem diagnostics: run after the modem + tqftpserv stack had time to work.
mount -t debugfs none /sys/kernel/debug 2>/dev/null
sleep 70

{
    echo "=== date ==="
    date
    echo "=== links ==="
    ip -br addr 2>&1
    echo "=== rfkill ==="
    rfkill list 2>&1
    echo "=== modules ==="
    lsmod 2>&1 | grep -iE "ath|mac80211|cfg80211|qmi|q6v5|qrtr|rproc"
    echo "=== remoteproc ==="
    for r in /sys/class/remoteproc/remoteproc*; do
        echo "-- $r name=$(cat $r/name 2>/dev/null) state=$(cat $r/state 2>/dev/null)"
    done 2>&1
    echo "=== bound drivers ==="
    readlink -f /sys/bus/platform/devices/18800000.wifi/driver 2>&1
    echo "=== deferred ==="
    cat /sys/kernel/debug/devices_deferred 2>&1
    echo "=== modem-up.log ==="
    cat /root/modem-up.log 2>&1
    echo "=== services ==="
    systemctl --no-pager --failed 2>&1
    journalctl -b --no-pager -u qrtr-smd -u pd-mapper -u rmtfs -u tqftpserv -u modem-boot 2>&1 | tail -40
    echo "=== qrtr services ==="
    cat /sys/kernel/debug/qrtr/ns 2>/dev/null | head -30
    echo "=== dmesg wifi/modem ==="
    dmesg 2>&1 | grep -iE "ath10k|wlan|wcn|qmi|modem|q6v5|remoteproc|tqftp" | tail -60
    echo "=== wifi scan ==="
    nmcli -f SSID,SIGNAL dev wifi list 2>&1 | head -15
} > /root/netdiag.txt 2>&1

sync
echo "NETDIAG done, see /root/netdiag.txt" > /dev/kmsg
