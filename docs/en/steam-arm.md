# Steam on ARM: an honest report

`#Steam` `#Wine` `#Box64` `#FEX` `#Hangover` `#DXVK` `#Adreno` `#ARM64` `#x86_64`

## Short version

There is **no native Steam client for ARM Linux**. Valve ships x86_64 (and 32-bit x86) binaries only.
Everything that “works on ARM” is Wine plus an x86 emulator inside. On this device the client never
became usable, and this document says exactly where it stopped.

## What was tried

1. **Hangover 11.16** (`hangover_11.16_debian13_trixie_arm64.tar`) — a Wine build for aarch64 that
   emulates only the application: ARM64EC + FEX for 64-bit, Box64 or FEX for 32-bit.
   Wine reported `wine-11.16 (Hangover)`, prefix bootstrapped, no missing host libraries.
2. **Silent install worked.** `wine SteamSetup.exe /S` with the default Box64 backend created
   `Program Files (x86)/Steam` with `Steam.exe`, `bin`, `public`. With
   `HODLL=libwow64fex.dll` (FEX) the same installer died with
   `virtual:virtual_setup_exception stack overflow` — so **Box64, not FEX**, for 32-bit installers.
3. **DXVK 2.7.1** installed properly: `arm64ec` DLLs into `system32`, `x32` into `syswow64`, with
   `native` overrides for `d3d8 d3d9 d3d10core d3d11 dxgi`, driver `x11` (Xwayland).
4. **Launcher flags:** `-no-cef-sandbox -cef-disable-gpu -noreactlogin`.

## Where it stopped

Steam's UI is Chromium (`steamwebhelper`). Under emulation it either crashes in a loop
(`Steamwebhelper cannot start up`, an upstream Hangover issue) or draws nothing. The workaround people
use is `export HODLL=libwow64fex.dll`, but that path already failed on the installer here.

A native Linux Steam client was also tried on this system: `steamrt64` downloads, then the client
dies on the Adreno/freedreno + Wayland combination before drawing a window.

## Why it is hard, in one paragraph

The Steam client is a 32-bit x86 Chromium application. To run it on aarch64 you need: a wow64 Wine
build, an x86→ARM dynamic recompiler good enough for Chromium's JIT-heavy code, GPU compositing
through DXVK/Vulkan on a mobile driver, and a browser sandbox that Wine does not really implement.
Each of those is individually solvable; together they are a stack of “almost”. Even when the client
starts, the *library UI* is the slowest part, and games add a second layer of x86 emulation plus
D3D→Vulkan translation.

## What actually works on this phone

| Path | Reality |
|---|---|
| **GameNative** (Android app, Box64 + Wine + Turnip) | Steam login, library, install, launch. The most usable option; GPU driver is the native Android one. |
| **Winlator** (Android) | Same idea, older, still works. |
| **Moonlight + Sunshine** | Streaming from a PC. Best performance by far — but needs a PC. |
| **Steam Link** | Streaming only, ARM client exists. |
| Hangover/Wine in Arch | Wine itself is fine; the Steam client is not. |

## Files kept here

`scripts/steam/steam-hangover.sh` — the launcher used in the experiments (records the flags, the log
path and the emulator choice). Useful as a starting point, not as a working Steam.

## If you want to continue

- Try `HODLL=libwow64fex.dll` in a **fresh** prefix (Box64-built prefixes sometimes survive the
  switch), and `-cef-disable-gpu` always.
- `winetricks corefonts vcrun2019` occasionally unsticks the launcher.
- Watch `~/.wine/drive_c/Program Files (x86)/Steam/logs/` — `bootstrap_log.txt` and
  `steamwebhelper.log` name the real failure.
- Expect a slow UI even on success. On Adreno 640, 2D/indie titles are realistic; anything from
  2015 onwards is not.
