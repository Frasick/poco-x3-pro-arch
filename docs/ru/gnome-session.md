# GNOME 51 на Wayland под greetd

`#GNOME` `#greetd` `#Wayland` `#mutter` `#systemd` `#logind` `#pam_systemd`

## Что видно

`greetd` запускает `gnome-session`, экран остаётся чёрным, в журнале
`gnome-session-init-worker` падает с SIGABRT, потом `start-limit-hit`. Либо `gnome-shell`
стартует, а `mutter` умирает с:

```
Failed to setup: Failed to find any matching session
Session 'user' is not a graphical session (type: 'tty')
```

## Две независимые причины

1. **Обёртка `dbus-run-session`.** Она создаёт *отдельную* шину, где нет
   `org.freedesktop.systemd1`. GNOME 51 поднимает сессию через systemd user manager
   (`gnome-session@gnome.target`) и без него сразу падает.
2. **Тип сессии `tty`.** `greetd` логинится через PAM, а `pam_systemd` регистрирует сессию в
   logind с типом из окружения *вызывающего* процесса. Ничего не задано → `tty`, а mutter
   отказывается работать вне графической сессии.

## Фикс

**Убрать обёртку.** Команда в greetd — один скрипт:

```toml
# /etc/greetd/config.toml
[default_session]
command = "/usr/local/bin/gnome-session-launch.sh"
user = "user"
```

`scripts/gnome/gnome-session-launch.sh` делает то, чем обёртка только притворялась:

- экспортирует `XDG_SESSION_TYPE=wayland`, `XDG_SESSION_CLASS=user`, `XDG_CURRENT_DESKTOP=GNOME`;
- ждёт `/run/user/<uid>/bus` и ставит `DBUS_SESSION_BUS_ADDRESS` на **systemd**-шину;
- `systemctl --user import-environment XDG_SESSION_TYPE …` (часть юнитов это проверяет);
- запускает `gnome-session --session=gnome`;
- **не** считает быстрый выход ошибкой: `gnome-session` возвращается сразу, а сессия живёт в
  user manager, поэтому скрипт следит за `gnome-session@gnome.target`;
- пишет всё в `~/.local/state/gnome-launch.log` и делает `sync` после каждой строки — лог
  выживает при жёстком ребуте.

**Тип сессии — в окружение сервиса**, чтобы `pam_systemd` его подхватил:

```ini
# /etc/systemd/system/greetd.service.d/20-session-type.conf
[Service]
Environment=XDG_SESSION_TYPE=wayland
Environment=XDG_SESSION_CLASS=user
Environment=XDG_SESSION_DESKTOP=gnome
```

Плюс адекватный рестарт (`10-restart.conf`), чтобы падения логировались, а не блокировались.

## Мелочи, которые кусались

- У `org.gnome.Shell@user.service` есть `AssertEnvironment=XDG_SESSION_TYPE=wayland`.
  Без переменной юнит просто пропускается, и экран чёрный *даже если* шина в порядке.
- Записи `xdg-autostart` в этой конфигурации не срабатывают, поэтому хелпер поворота запускает
  сам launcher.
- При здоровой загрузке `gnome-session` выходит с кодом 0. Следить надо за таргетом, а не за
  процессом, иначе получаешь ложные «падения».

## Проверка

```console
$ loginctl show-session $XDG_SESSION_ID -p Type -p Class
Type=wayland
Class=user
$ systemctl --user is-active gnome-session@gnome.target
active
$ tail -f ~/.local/state/gnome-launch.log
```
