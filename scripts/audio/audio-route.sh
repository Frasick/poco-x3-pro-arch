#!/bin/sh
# vayu: the speaker amplifiers (TAS2562 0x4c, TAS2564 0x4d) are fed from the
# quaternary MI2S port.  The UCM HiFi verb does the routing itself, but the
# raw state file may be stale, so enable the routing switch and the amplifier
# digital volume here, independent of the saved ALSA state.

i=0
while [ $i -lt 40 ]; do
    if amixer -c 0 sset 'QUAT_MI2S_RX Audio Mixer MultiMedia1' on >/dev/null 2>&1; then
        break
    fi
    i=$((i + 1))
    sleep 0.5
done

amixer -c 0 sset 'PRI_MI2S_RX Audio Mixer MultiMedia1' off >/dev/null 2>&1
amixer -c 0 sset 'Left Digital Volume Control' 110 >/dev/null 2>&1
amixer -c 0 sset 'Right Digital Volume Control' 110 >/dev/null 2>&1

exit 0
