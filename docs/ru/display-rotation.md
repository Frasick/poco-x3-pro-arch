# Экран: DPI и поворот на Wayland

`#Wayland` `#mutter` `#GNOME` `#DSI` `#rotation` `#HiDPI`

## В чём проблема

- В device tree **нет акселерометра**, поэтому автоматический поворот невозможен: угол неоткуда
  взять.
- На GNOME Wayland `xrandr`, `wlr-randr` и `kscreen-doctor` бесполезны — конфигурацией выходов
  владеет mutter.

## Что работает

`org.gnome.Mutter.DisplayConfig` через D-Bus. `GetCurrentState` отдаёт список мониторов,
`ApplyMonitorsConfig` применяет новую логическую раскладку с `transform` для каждого монитора.

Значения `wl_output_transform`, которыми пользуется mutter:

| значение | смысл |
|---|---|
| 0 | normal (для этой панели — портрет) |
| 1 | 90° |
| 2 | 180° |
| 3 | 270° |

На панели этого телефона **ландшафт = 3 (R270)**. `1` (R90) тоже выглядит как ландшафт, но
переворачивает картинку не в ту сторону — проверено на устройстве, «чинить» эти числа не надо.

Дробный масштаб `2.5` даёт ~432 dpi логически — это то, что нужно панели 1080×2400 на 6.67″.

## Скрипты

```console
# portrait / landscape / landscape2 (другая сторона) / toggle / show
/usr/local/bin/rotation-gnome.py landscape
/usr/local/bin/rotation-gnome.py portrait --scale 2.5
/usr/local/bin/rotation-gnome.py show
```

- `scripts/gnome/rotation-gnome.py` — сам клиент D-Bus (python-gobject),
- `scripts/gnome/rotation-gnome.sh` — обёртка с логом в `~/.local/state/rotation.log`,
- `scripts/gnome/rotation-boot-gnome.sh` — на старте сессии ставит портрет + масштаб 2.5,
  до 20 попыток (выход появляется через пару секунд),
- `scripts/gnome/rotate-screen.sh` + ярлык `.desktop` — кнопка в меню,
- запуск делает launcher, потому что `xdg-autostart` здесь не срабатывает.

## Мелочи

- Состояние читается из живого конфига mutter, а не из файла: кэш устаревает, как только повернёшь
  экран через штатные настройки.
- Запасной путь, который есть всегда: *Настройки → Дисплеи → Ориентация* и ярлык *Rotate screen*.
- Клавиатура экранная (dconf `a11y screen-keyboard-enabled=true`); GNOME сам её вызывает, когда
  поле получает фокус.
