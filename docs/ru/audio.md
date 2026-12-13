# Звук: динамики, которые почти молчат

`#ALSA` `#UCM` `#PipeWire` `#TAS2562` `#q6asm` `#Qualcomm`

## Что видно

Наушники работают, динамики либо молчат, либо **тише примерно на 40 дБ** даже на 100 %.
`alsamixer` показывает максимум, `amixer` принимает команды, результата нет.

## Три независимые причины

1. **Не тот порт I2S.** Усилители TAS2562 (`0x4c`) и TAS2564 (`0x4d`) сидят на
   **QUATERNARY MI2S** (AFE порт `0x16`), а не на PRIMARY. Маршрут должен быть
   `QUAT_MI2S_RX Audio Mixer MultiMedia1 = on`, `PRI_MI2S_RX … = off`. UCM-профиль *HiFi* это
   делает, но сохранённое состояние ALSA бывает устаревшим, поэтому
   `scripts/audio/audio-route.sh` применяет маршрут на каждой загрузке (`audio-route.service`).
2. **24-битный формат на этом тракте сломан.** При `S24_LE` усилитель ставит `RXWLEN=24B`, а DSP
   шлёт сэмплы в 32-битных слотах — отсюда −40 дБ. Патч ядра `scripts/audio/patch_s16.py` убирает
   `SNDRV_PCM_FMTBIT_S24_LE` из `q6asm-dai.c`, оставляя только `S16_LE`. Пересобрать
   `q6asm-dai.ko`, старый сохранить как `.bak`.
3. **0 дБ не там, где его ждёшь.** В `tas2562.c` пришлось поставить `volume_lvl = 110` в probe;
   иначе `alsactl restore` возвращает `0` (−110 дБ) и снова тишина.

Плюс профиль PipeWire должен быть **HiFi** (`[Out] Speaker`, стерео), а не `pro-audio`
(8 AUX-выходов): хранится в `~/.local/state/wireplumber/default-profile`.

## Проверка

```console
$ aplay -D hw:Pro,0 --dump-hw-params /dev/zero     # FORMAT: только S16_LE
$ amixer -c 0 sget 'QUAT_MI2S_RX Audio Mixer MultiMedia1'
$ wpctl status                                     # активный профиль: HiFi
$ systemctl start audio-diag                       # тон + дамп UCM -> /root/asoc.txt
```

## Файлы

| файл | что делает |
|---|---|
| `scripts/audio/audio-route.sh` | заново включает QUAT-маршрут и 0 дБ цифровой громкости |
| `scripts/audio/audio-route.service` | запускает его при загрузке |
| `scripts/audio/patch_s16.py` | патч ядра: убрать `S24_LE` из `q6asm-dai.c` |
| `scripts/audio/audio-diag.sh` | тестовый тон + дамп конфигурации карты |
| `scripts/audio/user-audio-diag.sh` | то же от имени пользователя, с состоянием PipeWire |
