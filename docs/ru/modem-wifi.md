# Wi-Fi требует модем: QRTR, rmtfs, pd-mapper, tqftpserv

`#QRTR` `#QMI` `#ath10k` `#WCN3990` `#rmtfs` `#pd-mapper` `#tqftpserv` `#Qualcomm`

## Что видно

`wlan0` не появляется вовсе, либо `ath10k_snoc` щупает устройство и падает с ошибкой QMI/таймаутом.
Файл прошивки Wi-Fi лежит в `/lib/firmware`, но ничего не грузится.

## Почему

На SM8150 прошивку WCN3990 (`wlanmdsp.mbn`) грузит **не ядро**, а **модемный DSP** (MPSS). И берёт
он её по **QRTR TFTP** у сервиса в userspace:

1. `qrtr` + `qrtr-smd` — транспорт до DSP,
2. `pd-mapper` отвечает «какой protection domain обслуживает сервис»,
3. `tqftpserv` отдаёт файлы (в том числе `wlanmdsp.mbn`) DSP,
4. `rmtfs` даёт DSP доступ к общей области «удалённой файловой системы»,
5. только после этого появляется QMI-сервис WLFW и начинает работать `ath10k_snoc`.

Пропустишь любой шаг — модем поднимется без прошивки Wi-Fi: ни `wlan0`, ни внятной ошибки.

## Порядок

```ini
qrtr-smd.service      modprobe qrtr qrtr-smd
pd-mapper.service     after qrtr-smd
tqftpserv.service     after pd-mapper
rmtfs.service         after qrtr-smd, ConditionPathExists=/dev/qcom_rmtfs_mem1
modem-boot.service    after всех, запускает /usr/local/bin/modem-up.sh
```

`scripts/modem/modem-up.sh` поднимает DSP и ждёт появления сервиса WLFW с таймаутом, чтобы
загрузка не висела вечно, если модем не отвечает.

## Бинарные помощники

`rmtfs`, `pd-mapper`, `tqftpserv` здесь **не лежат**. Собирай из
[pmaports](https://gitlab.com/postmarketOS/pmaports) (пакеты `rmtfs`, `pd-mapper`, `tqftpserv`) или
бери сборку своего дистрибутива, ставить в `/usr/local/bin/`.

## Мелочь про DNS

`NetworkManager` перезаписывает `/etc/resolv.conf` при каждом переподключении; в этой конфигурации
из-за этого отваливался DNS после выхода из сна. Лечится так:

```ini
# /etc/NetworkManager/conf.d/99-dns-none.conf
[main]
dns=none
```

и статический `/etc/resolv.conf` с `1.1.1.1`, `8.8.8.8`, `9.9.9.9`.

## Проверка

```console
# systemctl status qrtr-smd pd-mapper tqftpserv rmtfs modem-boot
# ls /dev/qcom_rmtfs_mem1
# dmesg | grep -iE 'ath10k|wlfw|qmi'
# ip link show wlan0
# nmcli -f SSID,SIGNAL dev wifi list
```
