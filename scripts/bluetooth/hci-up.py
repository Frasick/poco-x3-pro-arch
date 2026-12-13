#!/usr/bin/env python3
# "hciconfig hci0 up" without hciconfig.
#
# bluez 5.88 dropped hciconfig/hcitool from bluez-utils, but bringing the
# device up is exactly the ioctl that makes the kernel finish HCI setup for a
# controller that never got configured (that is what our hci0 looks like).
#
# Usage: hci-up.py [hci_index] [up|down]

import fcntl
import socket
import sys

HCIDEVUP = 0x400448C9
HCIDEVDOWN = 0x400448CA

idx = int(sys.argv[1]) if len(sys.argv) > 1 else 0
down = len(sys.argv) > 2 and sys.argv[2] == 'down'

try:
    sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW,
                         socket.BTPROTO_HCI)
except Exception as exc:  # noqa: BLE001
    print('hci%d: cannot open HCI socket: %s' % (idx, exc))
    sys.exit(1)

try:
    fcntl.ioctl(sock.fileno(), HCIDEVDOWN if down else HCIDEVUP, idx)
except OSError as exc:
    print('hci%d %s failed: %s' % (idx, 'down' if down else 'up', exc))
    sys.exit(1)

print('hci%d %s ok' % (idx, 'down' if down else 'up'))
