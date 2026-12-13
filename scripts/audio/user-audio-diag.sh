#!/bin/sh
# Runs inside the Plasma user session: reports whether PipeWire/wireplumber are
# alive and what sinks they expose.
sleep 70

{
    echo "=== date ==="
    date
    echo "=== user units ==="
    systemctl --user --no-pager list-units --all 'pipewire*' 'wireplumber*' 2>&1
    echo "=== status ==="
    systemctl --user --no-pager status pipewire.socket pipewire.service pipewire-pulse.socket wireplumber.service 2>&1 | head -60
    echo "=== wpctl status ==="
    wpctl status 2>&1
    echo "=== pactl info ==="
    pactl info 2>&1
    echo "=== pactl sinks ==="
    pactl list sinks short 2>&1
    echo "=== alsaucm verbs ==="
    alsaucm -c Pro list _verbs 2>&1
    echo "=== user journal ==="
    journalctl --user -n 100 --no-pager 2>&1
} > /var/tmp/user-audio.txt 2>&1
