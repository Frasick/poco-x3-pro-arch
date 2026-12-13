#!/bin/sh
# Start the GNOME session from greetd.
#
# Hard-won rules:
#  * never wrap this in dbus-run-session: gnome-session 51 starts the session
#    through the systemd user manager (gnome-session@gnome.target) and a private
#    bus has no org.freedesktop.systemd1;
#  * greetd logs the session in as type "tty" unless greetd.service exports
#    XDG_SESSION_TYPE=wayland (see greetd.service.d/20-session-type.conf),
#    and mutter refuses to run in a non-graphical logind session;
#  * /usr/bin/gnome-session returns almost immediately (the real session lives
#    in the user manager), so never treat a fast exit as a failure - watch the
#    systemd target instead.
#
# Logs: /home/user/.local/state/gnome-launch.log (synced after every line),
# gnome-session output in gnome-session.out, gnome-shell output in
# gnome-shell.log.
#
# Phosh is gone (package removed), so there is no fallback any more: three
# attempts, then a plain console with the log on screen.

state=/home/user/.local/state
log=$state/gnome-launch.log
out=$state/gnome-session.out
mkdir -p "$state" 2>/dev/null

say() {
    line="$(date '+%F %T') launcher: $*"
    echo "$line" >>"$log" 2>/dev/null
    ( echo "gnome-launcher: $*" >/dev/kmsg ) 2>/dev/null
    sync 2>/dev/null
}

dump() {
    {
        echo "--- session units ---"
        for u in gnome-session@gnome.target gnome-session-manager@gnome.service \
                 gnome-session-initialized.target gnome-session-services.target \
                 gnome-session-pre.target org.gnome.Shell@user.service; do
            printf '%s: ' "$u"
            systemctl --user show -p LoadState -p ActiveState -p SubState \
                -p Result -p AssertResult -p ConditionResult -p ExecMainStatus \
                "$u" 2>&1 | tr '\n' ' '
            echo
        done
        echo "--- failed user units ---"
        systemctl --user list-units --all --failed --no-pager 2>&1
        echo "--- gnome-session output ---"
        cat "$out" 2>&1
        echo "--- gnome-shell output ---"
        tail -n 80 "$state/gnome-shell.log" 2>&1
        echo "--- dmesg tail ---"
        dmesg 2>/dev/null | tail -n 30
    } >>"$log" 2>&1
    sync
}

: >"$log" 2>/dev/null
say "start uid=$(id -u) user=$USER tty=$XDG_VTNR"

export XDG_CURRENT_DESKTOP=GNOME
export XDG_SESSION_DESKTOP=gnome
export XDG_SESSION_TYPE=wayland
export XDG_SESSION_CLASS=user
[ -n "$XDG_RUNTIME_DIR" ] || export XDG_RUNTIME_DIR="/run/user/$(id -u)"

i=0
while [ "$i" -lt 30 ]; do
    if [ -S "$XDG_RUNTIME_DIR/bus" ]; then
        export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
        if systemctl --user show-environment >/dev/null 2>&1; then
            break
        fi
    fi
    i=$((i + 1))
    sleep 1
done
say "runtime=$XDG_RUNTIME_DIR bus=$DBUS_SESSION_BUS_ADDRESS waited=${i}s"
say "logind: $(loginctl show-session "${XDG_SESSION_ID:-auto}" -p Type -p Class -p Active -p Remote 2>&1 | tr '\n' ' ')"

systemctl --user import-environment \
    XDG_SESSION_TYPE XDG_SESSION_CLASS XDG_SESSION_DESKTOP \
    XDG_CURRENT_DESKTOP XDG_RUNTIME_DIR >>"$log" 2>&1
say "import rc=$? manager=$(systemctl --user is-system-running 2>&1)"

try=0
while [ "$try" -lt 3 ]; do
    try=$((try + 1))
    : >"$out"
    : >"$state/gnome-shell.log"
    if [ "$try" -eq 2 ]; then
        # Second chance with the software rasterizer: tells us at once whether
        # the first failure was the Adreno/Mesa driver.
        systemctl --user set-environment LIBGL_ALWAYS_SOFTWARE=1 \
            MESA_LOADER_DRIVER_OVERRIDE=swrast >>"$log" 2>&1
        say "try $try: forcing software rendering"
    fi
    started=$(date +%s)
    /usr/bin/gnome-session --session=gnome >>"$out" 2>&1
    say "try $try: gnome-session returned rc=$?"

    up=0
    s=0
    while [ "$s" -lt 60 ]; do
        if systemctl --user is-active --quiet gnome-session@gnome.target; then
            up=1
            break
        fi
        s=$((s + 1))
        sleep 1
    done
    if [ "$up" = 1 ]; then
        say "try $try: session target is up after ${s}s"
        s=0
        while systemctl --user is-active --quiet gnome-session@gnome.target; do
            s=$((s + 2))
            sleep 2
        done
        say "try $try: session target ended after ~${s}s"
        if [ "$s" -ge 30 ]; then
            say "session finished, greetd will restart us"
            exit 0
        fi
        say "try $try: session died too fast, counting as a failure"
    else
        say "try $try: session target never came up"
    fi

    dump
    sleep 2
done

say "GNOME failed 3 times, dropping to console (log above)"
while :; do
    sleep 3600
done
