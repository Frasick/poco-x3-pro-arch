#!/bin/sh
echo "kexec: script entered, cmdline=$(cat /proc/cmdline)" > /dev/kmsg
# Boot Ubuntu Touch (Halium) via kexec from the running Arch kernel.
# Triggered only when "utboot=1" is present in /proc/cmdline.
grep -q "utboot=1" /proc/cmdline || exit 0

KERNEL=/boot/ut/kernel
INITRD=/boot/ut/ramdisk.gz
DTB=/boot/ut/android.dtb
[ -f "$KERNEL" ] && [ -f "$INITRD" ] && [ -f "$DTB" ] || exit 0

CMD="BOOT=halium console=ttyMSM0 ignore_loglevel root=/dev/loop0 systempart=/dev/loop0 halium.volatile_userdata=1 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.selinux=permissive selinux=0 enforcing=0 loop.max_part=7 log_buf_len=8M utboot=1"

echo "kexec: loading Ubuntu Touch kernel" > /dev/kmsg
kexec -l "$KERNEL" --initrd="$INITRD" --dtb="$DTB" --command-line="$CMD" || exit 0
echo "kexec: jumping into Ubuntu Touch" > /dev/kmsg
kexec -e
