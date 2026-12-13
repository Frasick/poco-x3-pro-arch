#!/bin/sh
# Speaker check for the POCO X3 Pro (vayu) -- quiet edition.
# Nothing loud: we only verify which formats the card offers, which profile/
# channels PipeWire picks, and that both paths really run.  The only tone is a
# 2% amplitude 440 Hz blip, and the PipeWire one is played with the sink muted.

i=0
while [ $i -lt 40 ]; do
    [ -S /run/user/1001/bus ] && [ -S /run/user/1001/pipewire-0 ] && break
    i=$((i+1))
    sleep 1
done
sleep 3

OUT=/root/asoc.txt
U="runuser -u user -- env XDG_RUNTIME_DIR=/run/user/1001 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus"

: > $OUT

now() { date +"%s.%N"; }

{
    echo "=== date ==="
    date
    echo "=== cards ==="
    cat /proc/asound/cards
    echo "=== hw formats offered by pcm0p (must be S16_LE only) ==="
    timeout 5 aplay -D hw:Pro,0 --dump-hw-params /dev/zero 2>&1 | sed -n '/HW Params/,$p' | head -12
    echo "=== S24_LE must be refused now ==="
    timeout 4 aplay -D hw:Pro,0 -f S24_LE -c 2 -r 48000 /dev/zero 2>&1 | tail -3
    echo "s24_open_rc=$?"
    echo "=== mixer (route + volume) ==="
    for c in 'QUAT_MI2S_RX Audio Mixer MultiMedia1' 'PRI_MI2S_RX Audio Mixer MultiMedia1' \
             'Left Digital Volume Control' 'Right Digital Volume Control'; do
        amixer -c 0 sget "$c" 2>&1 | tail -2
    done
    echo "=== pipewire processes ==="
    ps ax 2>/dev/null | grep -a -e pipewire -e wireplumber | grep -av grep
    echo "=== card profile ==="
    $U pactl list cards 2>&1 | grep -aE "^\s+Name:|Active Profile:|Available profile" | head -20
    echo "=== force HiFi if the saved default profile did not stick ==="
    prof=$($U pactl list cards 2>&1 | grep -a "Active Profile:" | head -1)
    echo "before:$prof"
    case "$prof" in
        *HiFi*) echo "already HiFi" ;;
        *) $U pactl set-card-profile alsa_card.platform-sound HiFi 2>&1; echo "set-card-profile rc=$?" ;;
    esac
    sleep 1
    $U pactl list cards 2>&1 | grep -a "Active Profile:" | head -1
    echo "=== sinks ==="
    $U pactl list sinks 2>&1 | grep -aE "^\s+Name:|Description:|Sample Spec:|Channel Map:|Mute:"
    echo "=== default sink ==="
    $U pactl get-default-sink 2>&1
} >> $OUT 2>&1

# quiet tone: 2% amplitude, 1 s, stereo 48k
{
    echo ""
    echo "=== quiet tone file (2% amplitude, 1 s) ==="
    python3 - <<'PY'
import math, struct, wave
w = wave.open("/tmp/tone.wav", "wb")
w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
for i in range(48000):
    v = int(300 * math.sin(2 * math.pi * 440 * i / 48000))
    w.writeframes(struct.pack("<hh", v, v))
w.close()
print("wav ok, peak=300/32767")
PY
    chmod 644 /tmp/tone.wav
    echo "=== TEST 1: direct ALSA, hw:Pro,0, S16_LE 2ch 48k ==="
    t0=$(now)
    timeout 8 aplay -D hw:Pro,0 /tmp/tone.wav 2>&1 | tail -5
    echo "--- aplay rc=$? started=$t0 ended=$(now)"
    cat /proc/asound/card0/pcm0p/sub0/hw_params 2>&1 | head -6
} >> $OUT 2>&1

{
    echo ""
    echo "=== TEST 2: through PipeWire, sink MUTED (silent, only checks negotiation) ==="
    $U pactl set-sink-mute @DEFAULT_SINK@ 1 2>&1
    $U pactl set-sink-volume @DEFAULT_SINK@ 30% 2>&1
    t0=$(now)
    timeout 8 $U pw-play /tmp/tone.wav 2>&1
    echo "--- pw-play rc=$? started=$t0 ended=$(now)"
    sleep 1
    echo "--- pcm0p during playback ---"
    cat /proc/asound/card0/pcm0p/sub0/status 2>&1
    cat /proc/asound/card0/pcm0p/sub0/hw_params 2>&1 | head -6
    echo "--- sink after ---"
    $U pactl list sinks 2>&1 | grep -aE "^\s+Name:|Sample Spec:|Channel Map:"
    echo "--- unmute, volume 30% (quiet on purpose) ---"
    $U pactl set-sink-volume @DEFAULT_SINK@ 30% 2>&1
    $U pactl set-sink-mute @DEFAULT_SINK@ 0 2>&1
    $U pactl list sinks 2>&1 | grep -aE "^\s+Name:|Volume:|Mute:" | head -8
    echo "--- dmesg ---"
    dmesg 2>&1 | tail -12
} >> $OUT 2>&1

sync
echo "AUDIODIAG done, see /root/asoc.txt" > /dev/kmsg
