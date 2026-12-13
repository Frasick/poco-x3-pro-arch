#!/bin/sh
# Boot the Qualcomm modem DSP and bring up the WCN3990 wifi.
#
# On sm8150 the WCN3990 firmware (wlanmdsp.mbn) is NOT loaded by the kernel:
# the modem DSP (MPSS) fetches it over QRTR-TFTP from tqftpserv, using pd-mapper
# to resolve the "wlan_pd" protection domain.  ath10k_snoc only sees the WLFW
# QMI service after that, so nothing works unless the modem is running.
LOG=/root/modem-up.log
exec >>"$LOG" 2>&1
echo "=== modem-up $(date) ==="

modprobe -a qrtr qrtr-smd qcom_q6v5 qcom_common qcom_pil_info qcom_sysmon qcom_q6v5_pas
echo "modprobe rc=$?"

# find the modem remoteproc (name may vary)
MODEM_RPROC=""
i=0
while [ $i -lt 20 ]; do
    for r in /sys/class/remoteproc/remoteproc*; do
        [ -e "$r/name" ] || continue
        if [ "$(cat "$r/name" 2>/dev/null)" = "modem" ]; then
            MODEM_RPROC="$r"
            break
        fi
    done
    [ -n "$MODEM_RPROC" ] && break
    sleep 1
    i=$((i + 1))
done

if [ -z "$MODEM_RPROC" ]; then
    echo "no modem remoteproc found"
    ls -l /sys/class/remoteproc/ 2>&1
    exit 0
fi

echo "modem: $MODEM_RPROC state=$(cat "$MODEM_RPROC/state" 2>/dev/null)"
if [ "$(cat "$MODEM_RPROC/state" 2>/dev/null)" != "running" ]; then
    echo start > "$MODEM_RPROC/state"
    echo "start rc=$?"
fi
sleep 3
echo "modem state=$(cat "$MODEM_RPROC/state" 2>/dev/null)"

# Give the modem time to pull wlanmdsp.mbn and start the WLFW QMI service,
# then reload ath10k so it binds to that service.
i=0
while [ $i -lt 6 ]; do
    sleep 5
    if [ -d /sys/class/net/wlan0 ] || ip link show wlan0 >/dev/null 2>&1; then
        echo "wlan0 appeared after $((i * 5 + 3))s"
        break
    fi
    echo "no wlan0 yet (t=$((i * 5 + 3))s)"
    if [ $i -eq 4 ]; then
        echo "reloading ath10k_snoc"
        modprobe -r ath10k_snoc 2>/dev/null
        modprobe ath10k_snoc
        echo "reload rc=$?"
    fi
    i=$((i + 1))
done

echo "=== final ==="
ip -br link 2>&1
modinfo -F filename ath10k_snoc 2>/dev/null
cat "$MODEM_RPROC/state" 2>/dev/null
sync
