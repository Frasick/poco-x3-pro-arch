<div align="center">

# POCO X3 Pro · Arch Linux ARM · GNOME

**Real desktop Linux on a 2021 Poco. Mainline kernel, Wayland session, working Bluetooth, working audio.**

`#PocoX3Pro` `#vayu` `#ArchLinuxARM` `#ALARM` `#postmarketOS` `#mainline` `#GNOME` `#Wayland` `#LinuxOnPhone` `#MobileLinux` `#LinuxMobile` `#Snapdragon860` `#SM8150` `#Adreno640` `#freedreno` `#Qualcomm` `#BlueZ` `#zram` `#ARM64` `#DXVK` `#Wine` `#Box64` `#FEX` `#Hangover` `#Steam`

[![Device](https://img.shields.io/badge/device-POCO%20X3%20Pro%20(vayu)-blue)](#hardware)
[![Distro](https://img.shields.io/badge/distro-Arch%20Linux%20ARM-1793d1)](#)
[![Desktop](https://img.shields.io/badge/desktop-GNOME%2051%20Wayland-4a86cf)](#)
[![Kernel](https://img.shields.io/badge/kernel-7.0.0--sm8150-green)](#)
[![Status](https://img.shields.io/badge/bluetooth-working-brightgreen)](#bluetooth)

</div>

---

## English

### What this is

A field report turned into a working setup: **Arch Linux ARM + GNOME (Wayland)** booting on a
POCO X3 Pro (`vayu`, Snapdragon 860 / SM8150) with a **mainline postmarketOS kernel**, plus every
patch, script and unit that was needed to make the phone actually usable as a small laptop:

- GNOME on Wayland through `greetd` (no broken `dbus-run-session` wrapper)
- **Bluetooth that works** — the controller shipped with a zero BD address, so the kernel closed it
  after setup. Fixed with a userspace `mgmt` client that writes a public address into the running
  firmware before `bluetoothd` starts.
- Audio through ALSA UCM + a kernel quirk patch (`S16_LE` only) and an I2S route fix
- Wi-Fi that comes up, because the modem DSP has to fetch `wlanmdsp.mbn` first (QRTR/TFTP stack)
- Rotation and DPI through `org.gnome.Mutter.DisplayConfig` (no `xrandr` on Wayland)
- zram (zstd) **and** a 4 GB on-disk swapfile as a last resort before the OOM killer
- Honest notes about what does **not** work: real Steam on ARM

Everything here was collected on one device, by rebooting it a few hundred times. No vendor
partitions were touched, the Android bootloader was not modified.

### Hardware

| | |
|---|---|
| Device | POCO X3 Pro (`vayu`, `bhima`) |
| SoC | Qualcomm Snapdragon 860 (SM8150) |
| GPU | Adreno 640, freedreno + Vulkan 1.4 (Mesa 26) |
| RAM | 6 GB + zram |
| Panel | 1080×2400 DSI, 2.5× fractional scale in GNOME |
| Wi-Fi/BT | WCN3990 (ath10k_snoc + hci_qca over UART) |
| Kernel | `7.0.0-sm8150`, mainline postmarketOS tree |
| Rootfs | `/dev/block/sda31`, ext4, 54 GB |

### Quick start

```bash
# All scripts assume root and the paths below.
install -Dm755 scripts/bluetooth/bt-set-address.py /usr/local/bin/bt-set-address.py
install -Dm644 scripts/bluetooth/bt-set-address.service /etc/systemd/system/bt-set-address.service
systemctl enable bt-set-address.service

install -Dm755 scripts/gnome/gnome-session-launch.sh /usr/local/bin/gnome-session-launch.sh
install -Dm644 etc/greetd/greetd.service.d/20-session-type.conf \
    /etc/systemd/system/greetd.service.d/20-session-type.conf

install -Dm755 scripts/boot/zram-setup.sh /usr/local/bin/zram-setup.sh
install -Dm644 scripts/boot/zram-swap.service /etc/systemd/system/zram-swap.service
systemctl enable zram-swap.service
```

Then read the topic docs — each one explains the **symptom**, the **real cause** and the **fix**.

### Documentation

| Topic | English | Русский |
|---|---|---|
| Bluetooth / BD address | [docs/en/bluetooth.md](docs/en/bluetooth.md) | [docs/ru/bluetooth.md](docs/ru/bluetooth.md) |
| GNOME session on Wayland | [docs/en/gnome-session.md](docs/en/gnome-session.md) | [docs/ru/gnome-session.md](docs/ru/gnome-session.md) |
| Display, DPI, rotation | [docs/en/display-rotation.md](docs/en/display-rotation.md) | [docs/ru/display-rotation.md](docs/ru/display-rotation.md) |
| Audio (speakers, UCM) | [docs/en/audio.md](docs/en/audio.md) | [docs/ru/audio.md](docs/ru/audio.md) |
| Memory: zram + swapfile | [docs/en/memory-swap.md](docs/en/memory-swap.md) | [docs/ru/memory-swap.md](docs/ru/memory-swap.md) |
| Modem → Wi-Fi (QRTR) | [docs/en/modem-wifi.md](docs/en/modem-wifi.md) | [docs/ru/modem-wifi.md](docs/ru/modem-wifi.md) |
| Steam on ARM: what really happens | [docs/en/steam-arm.md](docs/en/steam-arm.md) | [docs/ru/steam-arm.md](docs/ru/steam-arm.md) |

### Repository layout

```
scripts/bluetooth/   mgmt client that sets the public BD address + unit
scripts/boot/        zram, boot diagnostics, touch probe, kexec helper
scripts/gnome/       greetd launcher, rotation via Mutter, session diagnostics
scripts/audio/       ALSA UCM route fix, speaker diagnostics, S16_LE kernel patch
scripts/modem/       QRTR / rmtfs / pd-mapper / tqftpserv / modem bring-up
scripts/steam/       the Wine launcher used during the Steam experiments
firmware/vayu/       vendor Bluetooth firmware + checksums (see its README)
etc/                 example configs: greetd drop-ins, sysctl, NM, getty autologin
```

### Warnings

- Bluetooth firmware in `firmware/vayu/` is **proprietary Qualcomm code**, extracted from the
  author's own `/vendor/bt_firmware/image/` partition. No license is claimed; it is provided for
  interoperability/repair only. Prefer copying it from your own device.
- The Wi-Fi/modem stack needs binary helpers (`rmtfs`, `pd-mapper`, `tqftpserv`) that are **not**
  mirrored here — build them from [pmaports](https://gitlab.com/postmarketOS/pmaports) or your distro.
- Nothing here touches `boot`/`vendor`/`modem` partitions. Multi-boot with Android stays intact.
- Values like the Bluetooth MAC in the published scripts are **placeholders** now.

---

## Русский

### Что это

Отчёт о возне с телефоном, превращённый в рабочий набор: **Arch Linux ARM + GNOME (Wayland)**
на POCO X3 Pro (`vayu`, Snapdragon 860 / SM8150) с **mainline-ядром от postmarketOS** и всеми
скриптами, юнитами и патчами, которые понадобились, чтобы телефон стал похож на маленький ноутбук:

- GNOME на Wayland через `greetd` (без сломанной обёртки `dbus-run-session`)
- **Работающий Bluetooth** — контроллер стартовал с нулевым BD-адресом, и ядро гасило его сразу
  после инициализации. Лечится userspace-клиентом `mgmt`, который вписывает адрес в живую
  прошивку до запуска `bluetoothd`.
- Звук через ALSA UCM, патч ядра (только `S16_LE`) и фикс маршрута I2S на усилители
- Wi-Fi поднимается, потому что модемный DSP сначала должен забрать `wlanmdsp.mbn`
  (стек QRTR/TFTP)
- Поворот и DPI через `org.gnome.Mutter.DisplayConfig` (`xrandr` на Wayland не работает)
- zram (zstd) **и** файл подкачки 4 ГБ на диске — чтобы OOM killer не убивал приложения
- Честный раздел о том, что **не** работает: настоящий Steam на ARM

Всё собрано на одном устройстве, за несколько сотен перезагрузок. Вендорские разделы не тронуты,
загрузчик Android не менялся.

### Быстрый старт

Команды те же, что в английском блоке выше — пути и юниты идентичны. Дальше открывай нужную
тему в `docs/ru/`: там разобрано «что видно», «почему» и «что делать».

### Что внутри

```
scripts/bluetooth/   клиент mgmt, который задаёт публичный BD-адрес
scripts/boot/        zram, диагностика загрузки, тач, kexec
scripts/gnome/       запуск GNOME из greetd, поворот через Mutter, диагностика сессии
scripts/audio/       маршрут ALSA UCM, диагностика динамиков, патч ядра S16_LE
scripts/modem/       QRTR / rmtfs / pd-mapper / tqftpserv / подъём модема
scripts/steam/       launcher для Wine, использованный в опытах со Steam
firmware/vayu/       вендорская прошивка Bluetooth + контрольные суммы
etc/                 примеры конфигов: greetd, sysctl, NetworkManager, автологин
```

### Предупреждения

- Прошивка Bluetooth в `firmware/vayu/` — **проприетарный код Qualcomm**, снятый с собственного
  раздела `/vendor/bt_firmware/image/`. Лицензия не заявляется, файлы лежат для совместимости и
  ремонта. Лучше копировать со своего телефона.
- Для Wi-Fi/модема нужны бинарники `rmtfs`, `pd-mapper`, `tqftpserv` — здесь их **нет**, собирай
  из [pmaports](https://gitlab.com/postmarketOS/pmaports).
- Ничего не пишет в разделы `boot`/`vendor`/`modem`, мультизагрузка с Android не ломается.
- MAC-адреса в опубликованных скриптах заменены на заглушки.

---

## Credits

- [postmarketOS](https://postmarketos.org) — mainline kernel, device tree, sm8150 bring-up
- [Arch Linux ARM](https://archlinuxarm.org) — packages
- [BlueZ](https://github.com/bluez/bluez) — the mgmt API, and its quirks
- [Hangover](https://github.com/AndreRH/hangover), [Box64](https://github.com/ptitSeb/box64),
  [FEX-Emu](https://github.com/FEX-Emu/FEX) — the ARM/x86 emulation stack tried for Steam

License: MIT for all scripts and docs (see `LICENSE`), firmware excluded (see `NOTICE`).
