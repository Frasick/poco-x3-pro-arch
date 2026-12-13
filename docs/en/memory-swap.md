# Memory: zram first, swapfile as a safety net

`#zram` `#swap` `#OOM` `#zstd` `#swappiness` `#linuxmobile`

## Why both

The phone has 6 GB of RAM and no user-visible way to add more. Two different mechanisms help:

| | zram | swapfile |
|---|---|---|
| media | RAM, compressed (zstd) | eMMC, uncompressed |
| speed | fast | slow, wears the flash |
| wears out storage | never | yes |
| survives a full zram | — | yes |

So: **zram is the working swap, the swapfile is the parachute.**

## zram

```console
# ZRAM_SIZE=5G /usr/local/bin/zram-setup.sh start
# zramctl
NAME       ALGORITHM DISKSIZE DATA COMPR
/dev/zram0 zstd          5G   4K   59B
```

- `scripts/boot/zram-setup.sh` — `start|stop`, size via `ZRAM_SIZE` (default `5G`),
- `scripts/boot/zram-swap.service` — oneshot at boot, `swapon -p 100`,
- `/etc/modules-load.d/zram.conf` — load the module early,
- `/etc/sysctl.d/99-zram.conf`:

```
vm.swappiness = 150
vm.page-cluster = 0
```

`swappiness=150` is deliberate: with compressed RAM, swapping out early is cheap and keeps page
cache for the filesystem. `page-cluster=0` disables swap readahead — random single pages are what
zram wants, readahead just wastes CPU.

## swapfile

```
/swapfile none swap defaults,pri=-2 0 0
```

4 GB on the root filesystem, created with `fallocate`, formatted with `mkswap`. Priority `-2` is
**lower** than zram's `100`, so the kernel fills zram first and only touches the disk when
compression has nothing left to give.

```console
# fallocate -l 4G /swapfile && chmod 600 /swapfile && mkswap /swapfile
# echo '/swapfile none swap defaults,pri=-2 0 0' >> /etc/fstab
```

Do **not** make it 6 GB “to be safe”: once the kernel starts swapping to flash, the phone becomes a
slideshow, and a bigger file only delays the moment when you notice. The point of the swapfile is to
turn “app silently killed” into “system is slow for a while”.

## Verify

```console
$ cat /proc/swaps
Filename      Type       Size       Used  Priority
/dev/zram0    partition  5242876    0     100
/swapfile     file       4194300    0     -2
$ free -m
```

## Rollback

```console
# sed -i '\|^/swapfile |d' /etc/fstab && rm /swapfile
# systemctl disable --now zram-swap.service
```
