# Память: сначала zram, файл подкачки — как парашют

`#zram` `#swap` `#OOM` `#zstd` `#swappiness` `#linuxmobile`

## Зачем оба

В телефоне 6 ГБ памяти, добавить неоткуда. Помогают два разных механизма:

| | zram | swapfile |
|---|---|---|
| носитель | оперативка, со сжатием zstd | eMMC, без сжатия |
| скорость | быстрая | медленная, изнашивает флешку |
| износ | нет | есть |
| выручает, когда zram забит | — | да |

Итого: **zram — рабочая подкачка, swapfile — страховка.**

## zram

```console
# ZRAM_SIZE=5G /usr/local/bin/zram-setup.sh start
# zramctl
NAME       ALGORITHM DISKSIZE DATA COMPR
/dev/zram0 zstd          5G   4K   59B
```

- `scripts/boot/zram-setup.sh` — `start|stop`, размер через `ZRAM_SIZE` (по умолчанию `5G`),
- `scripts/boot/zram-swap.service` — oneshot при загрузке, `swapon -p 100`,
- `/etc/modules-load.d/zram.conf` — модуль грузится раньше,
- `/etc/sysctl.d/99-zram.conf`:

```
vm.swappiness = 150
vm.page-cluster = 0
```

`swappiness=150` — намеренно: когда подкачка сжимается в памяти, свопить рано дешево и освобождает
page cache под файловую систему. `page-cluster=0` отключает readahead для свопа — zram нужны
одиночные случайные страницы, предчтение только жжёт CPU.

## Файл подкачки

```
/swapfile none swap defaults,pri=-2 0 0
```

4 ГБ на корневой файловой системе, создан через `fallocate`, размечен `mkswap`. Приоритет `-2`
**ниже**, чем `100` у zram, поэтому ядро сначала добивает сжатую память и только потом лезет на диск.

```console
# fallocate -l 4G /swapfile && chmod 600 /swapfile && mkswap /swapfile
# echo '/swapfile none swap defaults,pri=-2 0 0' >> /etc/fstab
```

Не надо делать 6 ГБ «чтобы наверняка»: как только ядро начнёт свопить на флешку, телефон
превратится в слайд-шоу, и большой файл только оттянет момент, когда это станет заметно. Смысл
файла в том, чтобы «приложение молча умерло» превратилось в «система тормозит, но живёт».

## Проверка

```console
$ cat /proc/swaps
Filename      Type       Size       Used  Priority
/dev/zram0    partition  5242876    0     100
/swapfile     file       4194300    0     -2
$ free -m
```

## Откат

```console
# sed -i '\|^/swapfile |d' /etc/fstab && rm /swapfile
# systemctl disable --now zram-swap.service
```
