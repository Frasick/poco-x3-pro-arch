# Bluetooth: адаптер, которого нет

`#BlueZ` `#mgmt` `#Qualcomm` `#WCN3990` `#hci_qca` `#bdaddr` `#ARM64`

## Что видно

В `dmesg` всё хорошо:

```
Bluetooth: hci0: QCA Downloading qca/crbtfw21.tlv
Bluetooth: hci0: QCA Downloading qca/crnv21.bin
Bluetooth: hci0: QCA setup on UART is completed
```

А по факту:

```console
# btmgmt info
Index list with 0 items
# bluetoothctl show
No default controller available
# hcitool / HCIDEVUP
OSError: [Errno 95] Operation not supported
```

Симлинк `/sys/class/bluetooth/hci0` есть, но у него **нет** атрибутов `address`, `name`, `bus` —
устройство не дожило до регистрации.

## Причина

Контроллер выходит из прошивки с **нулевым BD-адресом** (`00:00:00:00:00:00`). Сразу после setup
в `net/bluetooth/hci_core.c` стоит проверка:

```c
if (rfkilled || UNCONFIGURED ||
    (dev_type == HCI_PRIMARY &&
     bdaddr == 00:00:00:00:00:00 && static_addr == 00:00:00:00:00:00)) {
        hci_dev_do_close(hdev);      /* контроллер гасится */
}
```

Драйвер отчитывается «всё ок», а ядро закрывает устройство: mgmt не объявляет ни одного индекса,
`bluetoothd` не с чем работать, любой `HCIDEVUP` даёт `EOPNOTSUPP`.

Обычные пути не подходят:

- в DTB у `soc/qcom,qup_uart@0xc8c000` **нет** свойства `local-bd-address`, а править device tree —
  значит лезть в загрузчик (нельзя, мультизагрузка с Android);
- `btmgmt public-addr` бесполезен: mgmt ещё не знает индекса.

Зато драйвер **умеет** записать адрес: `hci_qca` ставит `HCI_QUIRK_USE_BDADDR_PROPERTY` и
`hdev->set_bdaddr = qca_set_bdaddr()`, который пишет адрес в работающую прошивку vendor-командой.
Нужно только попросить — это и делает `MGMT_OP_SET_PUBLIC_ADDRESS` (0x0039).

## Что делает фикс

`scripts/bluetooth/bt-set-address.py` запускается **до** `bluetooth.service`:

1. ждёт `/sys/class/bluetooth/hci0`,
2. даёт драйверу ~5 с закончить свой setup (он один раз открывает и закрывает контроллер),
3. спрашивает `MGMT_OP_READ_INDEX_LIST`; если контроллер уже объявлен — выходит,
4. иначе шлёт `MGMT_OP_SET_PUBLIC_ADDRESS` с твоим настоящим адресом,
5. на `REJECTED` гасит и повторяет, на `NOT_SUPPORTED` ждёт и пробует позже,
6. пишет всё в `/root/bt-set.log`.

### Где взять свой адрес

Чужой брать нельзя. На стороне Android:

```console
# grep Address /data/misc/bluedroid/bt_config.conf
Address = aa:bb:cc:dd:ee:ff
```

## Три грабли именно этой сборки ядра

1. **Номер control-канала.** В `include/net/bluetooth/hci_sock.h` дерева `7.0.0-sm8150` перечисление
   такое: `RAW 0, USER 1, MONITOR 2, CONTROL 3`. В апстриме `CONTROL 2`, `MONITOR 3`.
   С каналом 2 `bind` проходит, а `send()` возвращает `EOPNOTSUPP` — это monitor.
   Скрипт пробует 3, затем 2.
2. **Формат ответа.** Тело `MGMT_EV_CMD_COMPLETE` / `CMD_STATUS` — это
   `{ u16 opcode; u8 status; ... }`, **без поля index**. Если парсить как
   `{u16 opcode, u16 index, u8 status}`, все ответы молча теряются.
3. **Index-list командам нужен `MGMT_INDEX_NONE` (0xffff)**, иначе ядро отвечает `invalid index`.

Плюс мелочь: питоновский `AF_BLUETOOTH.bind()` делает htons для `hci_dev`/`hci_channel`, поэтому
bind идёт через `libc`/`ctypes` (`hci_dev = 0xffff`, `channel = 3`).

## Прошивка тоже важна

Generic-файлы из `linux-firmware` — не те, что у вендора:

| файл | vendor (`/vendor/bt_firmware/image/`) | linux-firmware |
|---|---|---|
| `crbtfw21.tlv` | 229812 б, md5 `3cc98802…3f0ad2` | 177060 б, md5 `4fceacf1…` |
| `crnv21.b47` | 4814 б, md5 `e2489653…` | — |
| `crnv21.bin` | 4587 б, md5 `e31b6b4f…` | |

board-id устройства = `0x2f` (47), поэтому Android берёт `crnv21.b47`, а mainline `btqca` просит
только `crnv21.bin`. Копируй вендорский `crnv21.b47` в `/lib/firmware/qca/crnv21.bin`.
Оба вендорских файла лежат в `firmware/vayu/`.

## Проверка

```console
# systemctl status bt-set-address
# cat /root/bt-set.log        # "OK: controller announced"
# btmgmt info                 # hci0, powered yes
# bluetoothctl show           # твой адрес, powered yes
```

Если в логе `not supported` — прошивка не принимает vendor-запись; если
`QCA Change address cmd failed` — адрес отклонён. Оба случая означают, что адрес надо брать
из другого источника (свойство в DTB — вне рамок этого репозитория).

## Откат

```console
# systemctl disable --now bt-set-address.service
# rm /usr/local/bin/bt-set-address.py /etc/systemd/system/bt-set-address.service
```
