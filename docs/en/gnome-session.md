# GNOME 51 on Wayland under greetd

`#GNOME` `#greetd` `#Wayland` `#mutter` `#systemd` `#logind` `#pam_systemd`

## Symptom

`greetd` starts `gnome-session`, the screen stays black, and the journal shows
`gnome-session-init-worker` aborting (SIGABRT), then `start-limit-hit`. Or `gnome-shell` starts and
`mutter` dies with:

```
Failed to setup: Failed to find any matching session
Session 'user' is not a graphical session (type: 'tty')
```

## Two independent causes

1. **`dbus-run-session` wrapper.** Wrapping the session in it creates a *private* bus with no
   `org.freedesktop.systemd1`. GNOME 51 starts the real session through the systemd user manager
   (`gnome-session@gnome.target`), so it aborts immediately.
2. **Session type `tty`.** `greetd` logs in through PAM; `pam_systemd` registers the logind session
   with the type taken from the *caller's* environment. With nothing set it becomes `tty`, and
   mutter refuses to run outside a graphical session.

## Fix

**Drop the wrapper.** `greetd` command becomes a single script:

```toml
# /etc/greetd/config.toml
[default_session]
command = "/usr/local/bin/gnome-session-launch.sh"
user = "user"
```

`scripts/gnome/gnome-session-launch.sh` does what the wrapper was pretending to do:

- exports `XDG_SESSION_TYPE=wayland`, `XDG_SESSION_CLASS=user`, `XDG_CURRENT_DESKTOP=GNOME`,
- waits for `/run/user/<uid>/bus`, then points `DBUS_SESSION_BUS_ADDRESS` at the **systemd** bus,
- `systemctl --user import-environment XDG_SESSION_TYPE …` (some units assert it),
- runs `gnome-session --session=gnome`,
- **never** treats a fast exit as failure: `gnome-session` returns while the session lives in the
  user manager, so the script watches `gnome-session@gnome.target` instead,
- writes everything to `~/.local/state/gnome-launch.log` and `sync`s after every line, so the log
  survives hard reboots.

**Set the session type in the service environment**, so `pam_systemd` picks it up:

```ini
# /etc/systemd/system/greetd.service.d/20-session-type.conf
[Service]
Environment=XDG_SESSION_TYPE=wayland
Environment=XDG_SESSION_CLASS=user
Environment=XDG_SESSION_DESKTOP=gnome
```

Plus a friendlier restart policy (`10-restart.conf`) so failures get logged instead of locking out.

## Details that bit us

- `org.gnome.Shell@user.service` has `AssertEnvironment=XDG_SESSION_TYPE=wayland`. Without the
  environment the shell unit is skipped and you get a black screen *even if* the bus is fine.
- `xdg-autostart` entries do not fire in this setup, so the rotation helper is started by the
  launcher itself.
- `gnome-session` exits with code 0 in a healthy boot. Watching the process, not the target, gives
  false failures.

## Verify

```console
$ loginctl show-session $XDG_SESSION_ID -p Type -p Class
Type=wayland
Class=user
$ systemctl --user is-active gnome-session@gnome.target
active
$ tail -f ~/.local/state/gnome-launch.log
```
