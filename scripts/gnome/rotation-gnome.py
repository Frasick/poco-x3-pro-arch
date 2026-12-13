#!/usr/bin/env python3
# Rotate / rescale the built-in panel through org.gnome.Mutter.DisplayConfig.
# Works on the running GNOME Wayland session (mutter has no xrandr there).
#
# Usage: rotation-gnome.py [toggle|portrait|landscape|landscape2|show] [--scale N]

import sys

from gi.repository import Gio, GLib

NAME = 'org.gnome.Mutter.DisplayConfig'
OBJ = '/org/gnome/Mutter/DisplayConfig'
IFACE = 'org.gnome.Mutter.DisplayConfig'
SIG = '(uua(iiduba(ssa{sv}))a{sv})'

# wl_output_transform values used by mutter
NORMAL = 0
R90 = 1
R270 = 3


def proxy():
    return Gio.DBusProxy.new_for_bus_sync(
        Gio.BusType.SESSION,
        Gio.DBusProxyFlags.NONE,
        None,
        NAME, OBJ, IFACE, None)


def get_state(p):
    return p.call_sync('GetCurrentState', None,
                       Gio.DBusCallFlags.NONE, -1, None).unpack()


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else 'toggle'

    scale = None
    if '--scale' in sys.argv:
        scale = float(sys.argv[sys.argv.index('--scale') + 1])

    p = proxy()
    serial, monitors, lms, props = get_state(p)

    if not lms:
        print('no logical monitors')
        return 1

    if mode == 'show':
        for (x, y, sc, tr, prim, ms, pr) in lms:
            print('logical %dx%d scale=%s transform=%s primary=%s monitors=%s'
                  % (x, y, sc, tr, prim, [m[0] for m in ms]))
        return 0

    cur = lms[0][3]
    if mode == 'portrait':
        target = NORMAL
    elif mode == 'landscape':
        target = R270
    elif mode == 'landscape2':
        target = R90
    else:
        target = NORMAL if cur != NORMAL else R270

    # Each logical monitor: (x, y, scale, transform, primary,
    #                        [(connector, mode_id, monitor_props)], props)
    out = []
    for (x, y, sc, tr, prim, ms, pr) in lms:
        out.append((x, y, scale if scale else sc, target, prim,
                    [(m[0], m[1], {}) for m in ms], {}))

    p.call_sync('ApplyMonitorsConfig',
                GLib.Variant(SIG, (serial, 1, out, {})),
                Gio.DBusCallFlags.NONE, -1, None)

    print('transform %s -> %s, scale %s' % (cur, target, scale if scale else cur))
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as exc:  # noqa: BLE001 - log and report
        print('rotation-gnome: %s' % exc, file=sys.stderr)
        sys.exit(1)
