#!/usr/bin/env python3
"""Give the QCA (WCN3990) controller its public BD address via the mgmt API.

Why: the controller comes up with a zero BD address (00:00:00:00:00:00), so the
kernel closes it right after setup and mgmt never announces an index -> no
adapter for bluetoothd.  The qca driver supports HCI_QUIRK_USE_BDADDR_PROPERTY
and a set_bdaddr() callback, so MGMT_OP_SET_PUBLIC_ADDRESS makes the kernel
write the address into the running firmware and power the controller on.

Usage: bt-set-address.py [AA:BB:CC:DD:EE:FF]
"""

import ctypes
import os
import socket
import struct
import sys
import time

MGMT_OP_READ_INDEX_LIST = 0x0003
MGMT_OP_SET_POWERED = 0x0005
MGMT_OP_READ_UNCONF_INDEX_LIST = 0x0036
MGMT_OP_SET_PUBLIC_ADDRESS = 0x0039

MGMT_EV_CMD_COMPLETE = 0x0001
MGMT_EV_CMD_STATUS = 0x0002

HCI_DEV_NONE = 0xFFFF
MGMT_INDEX_NONE = 0xFFFF
# include/net/bluetooth/hci_sock.h: RAW 0, USER 1, MONITOR 2, CONTROL 3 in the
# 7.0.0-sm8150 tree (upstream has CONTROL 2 / MONITOR 3), so probe both.
HCI_CHANNEL_CANDIDATES = (3, 2)

STATUS = {
    0x00: "success",
    0x01: "unknown command",
    0x02: "not connected",
    0x03: "failed",
    0x04: "connect failed",
    0x05: "auth failed",
    0x06: "not paired",
    0x07: "no resources",
    0x08: "timeout",
    0x09: "already connected",
    0x0A: "busy",
    0x0B: "rejected",
    0x0C: "not supported",
    0x0D: "invalid params",
    0x0E: "disabled",
    0x0F: "not powered",
    0x10: "cancelled",
    0x11: "invalid index",
    0x12: "rfkilled",
    0x13: "already paired",
    0x14: "not found",
}

DEFAULT_ADDR = "AA:BB:CC:DD:EE:FF"
LOG_PATH = "/root/bt-set.log"

_logfh = None


def log(msg):
    line = "%s %s" % (time.strftime("%H:%M:%S"), msg)
    print(line, flush=True)
    if _logfh is not None:
        try:
            _logfh.write(line + "\n")
            _logfh.flush()
        except OSError:
            pass


class _SockaddrHCI(ctypes.Structure):
    _fields_ = [("hci_family", ctypes.c_ushort),
                ("hci_dev", ctypes.c_ushort),
                ("hci_channel", ctypes.c_ushort)]


def bind_control(channel):
    """AF_BLUETOOTH raw socket bound to a mgmt control channel.

    Python's own AF_BLUETOOTH bind() byte-swaps the fields (htons on both
    hci_dev and hci_channel), which makes the control channel unreachable, so
    bind through libc instead.
    """
    sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW,
                         socket.BTPROTO_HCI)
    addr = _SockaddrHCI(socket.AF_BLUETOOTH, HCI_DEV_NONE, channel)
    libc = ctypes.CDLL(None, use_errno=True)
    libc.bind.restype = ctypes.c_int
    if libc.bind(sock.fileno(), ctypes.byref(addr),
                 ctypes.sizeof(addr)) != 0:
        errno = ctypes.get_errno()
        sock.close()
        raise OSError(errno, os.strerror(errno))
    sock.settimeout(5)
    return sock


def open_control():
    """Return a socket on whichever channel really is mgmt on this kernel."""
    for channel in HCI_CHANNEL_CANDIDATES:
        try:
            sock = bind_control(channel)
        except OSError as exc:
            log("control channel %d: bind failed: %s" % (channel, exc))
            continue
        status, _body = command(sock, MGMT_OP_READ_INDEX_LIST, MGMT_INDEX_NONE)
        if status is None:
            log("control channel %d: not mgmt, trying next" % channel)
            sock.close()
            continue
        log("mgmt control channel %d is alive" % channel)
        sock.settimeout(20)
        return sock
    return None


def command(sock, opcode, index, payload=b""):
    """Send one mgmt command, return (status, response-body-after-status)."""
    try:
        sock.send(struct.pack("<HHH", opcode, index, len(payload)) + payload)
    except OSError as exc:
        log("mgmt send opcode 0x%04x failed: %s" % (opcode, exc))
        return None, b""
    deadline = time.time() + 20
    while time.time() < deadline:
        try:
            data = sock.recv(4096)
        except socket.timeout:
            break
        if len(data) < 6:
            continue
        event, _index, length = struct.unpack("<HHH", data[:6])
        body = data[6:6 + length]
        if event not in (MGMT_EV_CMD_COMPLETE, MGMT_EV_CMD_STATUS):
            continue
        # both events start with { __le16 opcode; u8 status; ... }
        if len(body) < 3:
            continue
        r_opcode, status = struct.unpack("<HB", body[:3])
        if r_opcode != opcode:
            continue
        if event == MGMT_EV_CMD_COMPLETE:
            return status, body[3:]
        return status, b""
    return None, b""


def index_list(sock, opcode, label):
    # index-list commands take no device: mgmt index must be MGMT_INDEX_NONE
    status, body = command(sock, opcode, MGMT_INDEX_NONE)
    if status is None:
        log("%s: no answer from kernel" % label)
        return None
    if status != 0:
        log("%s: status %s" % (label, STATUS.get(status, hex(status))))
        return None
    if len(body) < 2:
        log("%s: short answer" % label)
        return None
    count = struct.unpack("<H", body[:2])[0]
    ids = []
    for i in range(count):
        off = 2 + i * 2
        if off + 2 <= len(body):
            ids.append(struct.unpack("<H", body[off:off + 2])[0])
    log("%s: %d controller(s) %s" % (label, count, ids))
    return ids


def wait_for_hci_node(seconds=90):
    for _ in range(seconds):
        if os.path.exists("/sys/class/bluetooth/hci0"):
            log("hci0 sysfs node is there")
            return True
        time.sleep(1)
    log("hci0 sysfs node never appeared")
    return False


def main():
    addr = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_ADDR
    global _logfh
    try:
        _logfh = open(LOG_PATH, "w", buffering=1)
    except OSError:
        _logfh = None
    try:
        raw = bytes.fromhex(addr.replace(":", "").replace("-", ""))
    except ValueError:
        log("bad address %r" % addr)
        return 2
    if len(raw) != 6:
        log("bad address %r" % addr)
        return 2
    # mgmt/hci bdaddr_t is little endian (LAP first)
    payload = raw[::-1]

    log("wanted public address %s" % addr)

    if not wait_for_hci_node():
        return 1

    # let the driver's own setup phase finish (it opens and closes the
    # controller once because of the zero address); ~2s in practice
    time.sleep(5)

    try:
        with open("/sys/class/bluetooth/hci0/address") as fh:
            log("hci0 sysfs address: %s" % fh.read().strip())
    except OSError:
        log("hci0 sysfs address: (not exported yet)")

    sock = open_control()
    if sock is None:
        log("no mgmt control channel available, giving up")
        return 1
    if index_list(sock, MGMT_OP_READ_INDEX_LIST, "index list"):
        log("controller is already announced, nothing to do")
        return 0
    index_list(sock, MGMT_OP_READ_UNCONF_INDEX_LIST, "unconf index list")

    for attempt in range(1, 31):
        status, _ = command(sock, MGMT_OP_SET_PUBLIC_ADDRESS, 0, payload)
        if status is None:
            log("attempt %d: no answer" % attempt)
            if attempt >= 2:
                log("mgmt interface is not answering, giving up")
                return 1
            time.sleep(1)
            continue
        if status == 0:
            log("attempt %d: address accepted by the kernel" % attempt)
            break
        log("attempt %d: set public address -> %s"
            % (attempt, STATUS.get(status, hex(status))))
        if status == 0x0B:  # rejected: controller is powered, power it off
            st, _ = command(sock, MGMT_OP_SET_POWERED, 0, b"\x00")
            log("powered off first: %s" % STATUS.get(st, st))
            time.sleep(2)
        elif status in (0x0A, 0x0C):  # busy / driver callback not set yet
            time.sleep(2)
        else:
            break
    else:
        log("giving up: address was never accepted")
        return 1

    ids = None
    for _ in range(10):
        ids = index_list(sock, MGMT_OP_READ_INDEX_LIST, "index list")
        if ids:
            break
        time.sleep(1)

    if not ids:
        log("no index yet, trying an explicit power on")
        st, _ = command(sock, MGMT_OP_SET_POWERED, 0, b"\x01")
        log("set powered -> %s" % STATUS.get(st, st))
        for _ in range(10):
            ids = index_list(sock, MGMT_OP_READ_INDEX_LIST, "index list")
            if ids:
                break
            time.sleep(1)

    try:
        with open("/sys/class/bluetooth/hci0/address") as fh:
            log("hci0 address: %s" % fh.read().strip())
    except OSError as exc:
        log("hci0 address unreadable: %s" % exc)

    if ids:
        log("OK: controller announced, adapter is usable")
        return 0

    log("FAILED: still no mgmt index")
    return 1


if __name__ == "__main__":
    sys.exit(main())
