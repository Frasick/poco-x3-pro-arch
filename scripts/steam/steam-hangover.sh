#!/bin/sh
# Launcher used while testing the Windows Steam client under Hangover
# (Wine 11.16 for aarch64). Kept as documentation of the attempt -- on this
# device the client never became usable, see docs/*/steam-arm.md.
#
# Layout assumed:
#   /usr/lib/wine            Hangover wine tree (from the hangover-11.16 debs)
#   /home/user/.wine-steam   WINEPREFIX, Steam under "Program Files (x86)/Steam"
#   DXVK 2.7.1: arm64ec -> system32, x32 -> syswow64, native overrides for
#               d3d8/d3d9/d3d10core/d3d11/dxgi, Graphics driver x11
#
# 32-bit Windows apps (Steam itself is 32-bit) go through Box64 by default;
# set HODLL=libwow64fex.dll to try FEX instead.
#
# Log: /tmp/steam-hangover.log

export WINEPREFIX=/home/user/.wine-steam
export WINEDEBUG=${WINEDEBUG:--all}
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
export DISPLAY=${DISPLAY:-}
export PULSE_LATENCY_MSEC=60

log=/tmp/steam-hangover.log
steam="$WINEPREFIX/drive_c/Program Files (x86)/Steam/steam.exe"

{
  echo "=== $(date '+%F %T') starting steam"
  echo "emulator: ${HODLL:-box64 (default)}"
  echo "prefix:   $WINEPREFIX"
} >"$log"

# -no-cef-sandbox   Wine has no real Chromium sandbox
# -cef-disable-gpu  CEF GPU compositing does not survive Wine + Adreno
# -noreactlogin     old login dialog instead of the CEF one
exec /usr/bin/wine "$steam" -no-cef-sandbox -cef-disable-gpu -noreactlogin "$@" >>"$log" 2>&1
