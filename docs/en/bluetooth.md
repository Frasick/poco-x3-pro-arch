# Bluetooth: the adapter that never appears

`#BlueZ` `#mgmt` `#Qualcomm` `#WCN3990` `#hci_qca` `#bdaddr` `#ARM64`

## Symptom

Everything looks fine in `dmesg`:

```
Bluetooth: hci0: QCA Downloading qca/crbtfw21.tlv
Bluetooth: hci0: QCA Downloading qca/crnv21.bin
Bluetooth: hci0: QCA setup on UART is completed
```

And yet:

```console
# btmgmt info
Index list with 0 items
# bluetoothctl show
No default controller available
# python3 -c 'import socket,fcntl; ...'    # HCIDEVUP
OSError: [Errno 95] Operation not supported
```

`/sys/class/bluetooth/hci0` exists as a symlink but has **no** `address`, `name` or `bus`
attributes: the device never finished registering.

## Root cause

The controller comes out of its firmware with a **zero BD address**
(`00:00:00:00:00:00`). Right after the setup phase `net/bluetooth/hci_core.c` does:

```c
if (hci_dev_test_flag(hdev, HCI_RFKILLED) ||
    hci_dev_test_flag(hdev, HCI_UNCONFIGURED) ||
    (hdev->dev_type == HCI_PRIMARY &&
     !bacmp(&hdev->bdaddr, BDADDR_ANY) &&
     !bacmp(&hdev->static_addr, BDADDR_ANY))) {
        hci_dev_clear_flag(hdev, HCI_AUTO_OFF);
        hci_dev_do_close(hdev);      /* <-- controller is switched off */
}
```

So the driver finishes happily, then the core closes the device. No mgmt index is announced,
`bluetoothd` has nothing to talk to, and any `HCIDEVUP` returns `EOPNOTSUPP`.

The usual fixes do not apply here:

- the DTB node `soc/qcom,qup_uart@0xc8c000` has **no `local-bd-address`** property, and patching
  the device tree means touching the bootloader (out of scope, multi-boot with Android);
- `btmgmt public-addr` cannot help: mgmt has no index to send it to.

But the driver **can** program the address: `hci_qca` sets
`HCI_QUIRK_USE_BDADDR_PROPERTY` and `hdev->set_bdaddr = qca_set_bdaddr()`, which writes the address
into the running firmware through a vendor command. Something has to ask for it — that is exactly
what `MGMT_OP_SET_PUBLIC_ADDRESS` (0x0039) does.

## The fix

`scripts/bluetooth/bt-set-address.py` runs **before** `bluetooth.service`:

1. waits for `/sys/class/bluetooth/hci0`,
2. gives the driver's own setup phase ~5 s (it opens and closes the device once),
3. asks `MGMT_OP_READ_INDEX_LIST`; if the controller is already announced — nothing to do,
4. otherwise sends `MGMT_OP_SET_PUBLIC_ADDRESS` with your real address,
5. retries on `REJECTED` (power off first) and on `NOT_SUPPORTED` (later),
6. writes everything to `/root/bt-set.log`.

### Get your own address

Never reuse somebody else's. On the Android side:

```console
# grep Address /data/misc/bluedroid/bt_config.conf
Address = aa:bb:cc:dd:ee:ff
```

## Three traps in this kernel build

These cost the most time, so they are worth repeating:

1. **Control channel number.** In
   `include/net/bluetooth/hci_sock.h` of the `7.0.0-sm8150` tree the enum is
   `RAW 0, USER 1, MONITOR 2, CONTROL 3`. Upstream has `CONTROL 2`, `MONITOR 3`.
   Binding channel 2 succeeds, then `send()` returns `EOPNOTSUPP` — because it is the monitor
   channel. The script probes 3 first, then 2.
2. **Response layout.** `MGMT_EV_CMD_COMPLETE` / `CMD_STATUS` bodies are
   `{ u16 opcode; u8 status; ... }` — **no index field**. Parsing `{u16 opcode, u16 index, u8 status}`
   silently drops every reply.
3. **Index-list commands need `MGMT_INDEX_NONE` (0xffff)** as the mgmt index, otherwise the kernel
   answers `invalid index`.

Also: Python's `AF_BLUETOOTH` `bind()` byte-swaps `hci_dev`/`hci_channel`, so the bind is done through
`libc` with `ctypes` (`hci_dev = 0xffff`, `channel = 3`).

## Firmware matters too

The generic blobs from `linux-firmware` are not the ones the vendor ships:

| file | vendor (`/vendor/bt_firmware/image/`) | linux-firmware |
|---|---|---|
| `crbtfw21.tlv` | 229812 B, md5 `3cc98802…3f0ad2` | 177060 B, md5 `4fceacf1…` |
| `crnv21.b47` | 4814 B, md5 `e2489653…` | — |
| `crnv21.bin` | 4587 B, md5 `e31b6b4f…` | |

Board id is `0x2f` (47), so Android loads `crnv21.b47`, while mainline `btqca` only asks for
`crnv21.bin`. Copy the vendor `crnv21.b47` to `/lib/firmware/qca/crnv21.bin`.
Both vendor files are in `firmware/vayu/`.

## Verify

```console
# systemctl status bt-set-address
# cat /root/bt-set.log        # "OK: controller announced"
# btmgmt info                 # hci0, powered yes
# bluetoothctl show           # your address, powered yes
```

If the log ends with `not supported` the firmware does not accept vendor write; if it ends with
`QCA Change address cmd failed` the address was rejected — both mean the controller needs a different
address source (DTB property, which is out of scope here).

## Rollback

```console
# systemctl disable --now bt-set-address.service
# rm /usr/local/bin/bt-set-address.py /etc/systemd/system/bt-set-address.service
```
