# Wi-Fi needs the modem: QRTR, rmtfs, pd-mapper, tqftpserv

`#QRTR` `#QMI` `#ath10k` `#WCN3990` `#rmtfs` `#pd-mapper` `#tqftpserv` `#Qualcomm`

## Symptom

`wlan0` never appears, or `ath10k_snoc` probes and then fails with a QMI/timeout error. The Wi-Fi
firmware file is present in `/lib/firmware`, yet nothing is loaded.

## Why

On SM8150 the WCN3990 Wi-Fi blob (`wlanmdsp.mbn`) is **not** loaded by the kernel. The **modem DSP**
(MPSS) loads it, and it fetches the file over a **QRTR TFTP** server running in userspace:

1. `qrtr` + `qrtr-smd` provide the transport to the DSP,
2. `pd-mapper` answers “which protection domain serves this service”,
3. `tqftpserv` serves files (including `wlanmdsp.mbn`) to the DSP,
4. `rmtfs` gives the DSP access to the shared “remote filesystem” memory region,
5. only then does the WLFW QMI service appear and `ath10k_snoc` start working.

Skip any of them and the modem boots without Wi-Fi firmware: no `wlan0`, no obvious error.

## Order

```ini
qrtr-smd.service      modprobe qrtr qrtr-smd
pd-mapper.service     after qrtr-smd
tqftpserv.service     after pd-mapper
rmtfs.service         after qrtr-smd, ConditionPathExists=/dev/qcom_rmtfs_mem1
modem-boot.service    after all of the above, runs /usr/local/bin/modem-up.sh
```

`scripts/modem/modem-up.sh` starts the DSP and waits for the WLFW service before returning, with a
timeout, so boot does not hang forever if the modem refuses.

## Binary helpers

`rmtfs`, `pd-mapper`, `tqftpserv` are **not** included here. Build them from
[pmaports](https://gitlab.com/postmarketOS/pmaports) (`rmtfs`, `pd-mapper`, `tqftpserv` packages) or
grab your distro's build, then install to `/usr/local/bin/`.

## DNS detail

`NetworkManager` rewrites `/etc/resolv.conf` on every reconnect; on this setup that broke DNS after
suspend. Fix:

```ini
# /etc/NetworkManager/conf.d/99-dns-none.conf
[main]
dns=none
```

and a static `/etc/resolv.conf` with `1.1.1.1`, `8.8.8.8`, `9.9.9.9`.

## Verify

```console
# systemctl status qrtr-smd pd-mapper tqftpserv rmtfs modem-boot
# ls /dev/qcom_rmtfs_mem1
# dmesg | grep -iE 'ath10k|wlfw|qmi'
# ip link show wlan0
# nmcli -f SSID,SIGNAL dev wifi list
```
