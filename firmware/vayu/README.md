# Vendor Bluetooth firmware (vayu / WCN3990)

These files are **proprietary Qualcomm code**, copied from the author's own device at
`/vendor/bt_firmware/image/`. No license is granted or claimed; they are published only for
interoperability and repair of hardware you own. Remove them if you are not comfortable with that —
the setup works with files pulled from your own phone.

| file | size | md5 | source |
|---|---|---|---|
| `crbtfw21.tlv` | 229812 | `3cc98802effa189bcaa2793e6dcf3ad2` | `/vendor/bt_firmware/image/crbtfw21.tlv` |
| `crnv21.b47` | 4814 | `e2489653ca9d5fa8896509b615444536` | `/vendor/bt_firmware/image/crnv21.b47` |
| `crnv21.bin` | 4814 | `e2489653ca9d5fa8896509b615444536` | same file, renamed |

## Why those names

- `board-id` of this board is `0x2f` (47), so Android loads the **`.b47`** NVM variant.
- mainline `btqca` only ever asks for `crnv21.bin`, it does not understand the board suffix.
  Therefore `crnv21.bin` here is a byte-identical copy of `crnv21.b47`.

## Compare with linux-firmware

| file | linux-firmware | note |
|---|---|---|
| `crbtfw21.tlv` | 177060 B, md5 `4fceacf111c621d93666aaeafc1eaf56` | different build, does not bring this controller up correctly |
| `crnv21.bin` | 4587 B, md5 `e31b6b4fc3eb807dac73b0838dfa3265` | wrong NVM for board id 47 |

## Install

```console
# cp crbtfw21.tlv /lib/firmware/qca/crbtfw21.tlv
# cp crnv21.b47  /lib/firmware/qca/crnv21.b47
# cp crnv21.b47  /lib/firmware/qca/crnv21.bin
# reboot
```

Keep the linux-firmware originals as `*.arch-linux-firmware` if you want an easy rollback.

## Pull them from your own device instead

```console
# adb pull /vendor/bt_firmware/image/crbtfw21.tlv
# adb pull /vendor/bt_firmware/image/crnv21.b47
# md5sum crbtfw21.tlv crnv21.b47      # must match the table above
```
