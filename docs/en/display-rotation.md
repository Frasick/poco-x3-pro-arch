# Display: DPI and rotation on Wayland

`#Wayland` `#mutter` `#GNOME` `#DSI` `#rotation` `#HiDPI`

## The problem

- The device tree has **no accelerometer**, so automatic rotation is impossible: there is nothing to
  read the angle from.
- On GNOME Wayland `xrandr`, `wlr-randr` and `kscreen-doctor` are useless — mutter owns the output
  configuration.

## What does work

`org.gnome.Mutter.DisplayConfig` over D-Bus. `GetCurrentState` returns the monitor list, and
`ApplyMonitorsConfig` applies a new logical layout with a `transform` per monitor.

`wl_output_transform` values used by mutter:

| value | meaning |
|---|---|
| 0 | normal (portrait on this panel) |
| 1 | 90° |
| 2 | 180° |
| 3 | 270° |

On this phone's panel **landscape = 3 (R270)**. `1` (R90) also looks like landscape but turns the
picture the wrong way — verified on hardware, so do not "fix" the numbers.

Fractional scale `2.5` gives ~432 dpi logical, which is what the 1080×2400 6.67" panel needs.

## Scripts

```console
# portrait / landscape / landscape2 (the other direction) / toggle / show
/usr/local/bin/rotation-gnome.py landscape
/usr/local/bin/rotation-gnome.py portrait --scale 2.5
/usr/local/bin/rotation-gnome.py show
```

- `scripts/gnome/rotation-gnome.py` — the actual D-Bus client (python-gobject),
- `scripts/gnome/rotation-gnome.sh` — wrapper that logs to `~/.local/state/rotation.log`,
- `scripts/gnome/rotation-boot-gnome.sh` — applies portrait + scale 2.5 at session start,
  retries up to 20 times (the output appears a couple of seconds late),
- `scripts/gnome/rotate-screen.sh` + a `.desktop` entry — a menu/tap shortcut,
- the launcher runs the boot helper, because `xdg-autostart` does not fire here.

## Notes

- State is read from the live mutter config, not from a file: a cached value goes stale as soon as
  you rotate with the fallback UI.
- Fallback that always exists: *Settings → Displays → Orientation*, and the *Rotate screen* desktop
  entry.
- The keyboard is on-screen (dconf `a11y screen-keyboard-enabled=true`); GNOME summons it by itself
  when a text field gets focus.
