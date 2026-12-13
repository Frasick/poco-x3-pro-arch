# Audio: speakers that are almost silent

`#ALSA` `#UCM` `#PipeWire` `#TAS2562` `#q6asm` `#Qualcomm`

## Symptom

Headphones fine, speakers either silent or **~40 dB too quiet** even at 100 %. `alsamixer` shows the
volume at maximum, `amixer` accepts every command, and nothing changes.

## Three separate causes

1. **Wrong I2S port.** The speaker amplifiers are TAS2562 (`0x4c`) and TAS2564 (`0x4d`) on the
   **QUATERNARY MI2S** (AFE port `0x16`), not on PRIMARY. The route must be
   `QUAT_MI2S_RX Audio Mixer MultiMedia1 = on`, `PRI_MI2S_RX … = off`. The UCM *HiFi* verb does it,
   but the saved ALSA state can be stale, so `scripts/audio/audio-route.sh` re-applies it at boot
   (`audio-route.service`).
2. **24-bit format is broken on this path.** With `S24_LE` the amp programs `RXWLEN=24B` while the
   DSP sends samples in 32-bit slots — result: about −40 dB. The kernel patch
   `scripts/audio/patch_s16.py` removes `SNDRV_PCM_FMTBIT_S24_LE` from `q6asm-dai.c`, leaving only
   `S16_LE`. Rebuild `q6asm-dai.ko`, keep the old one as `.bak`.
3. **Zero dB is not where the driver puts it.** `tas2562.c` had `volume_lvl = 110` in probe hacked in;
   otherwise `alsactl restore` brings back `0` (−110 dB) and everything is quiet again.

Also make sure PipeWire uses the **HiFi** profile (`[Out] Speaker`, stereo), not `pro-audio`
(8 AUX outputs): stored in `~/.local/state/wireplumber/default-profile`.

## Check

```console
$ aplay -D hw:Pro,0 --dump-hw-params /dev/zero     # FORMAT: S16_LE only
$ amixer -c 0 sget 'QUAT_MI2S_RX Audio Mixer MultiMedia1'
$ wpctl status                                     # active profile: HiFi
$ systemctl start audio-diag                       # tone + full UCM dump -> /root/asoc.txt
```

## Files

| file | what |
|---|---|
| `scripts/audio/audio-route.sh` | re-applies the QUAT route and 0 dB digital volume |
| `scripts/audio/audio-route.service` | runs it at boot |
| `scripts/audio/patch_s16.py` | kernel patch: drop `S24_LE` from `q6asm-dai.c` |
| `scripts/audio/audio-diag.sh` | plays a test tone, dumps the card config |
| `scripts/audio/user-audio-diag.sh` | same, as the desktop user, with PipeWire state |
