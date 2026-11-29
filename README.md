![Ship of Harkinian](docs/shiptitle.darkmode.png#gh-dark-mode-only)
![Ship of Harkinian](docs/shiptitle.lightmode.png#gh-light-mode-only)

# Ship of Harkinian for the DragonBox Pyra

This is an unofficial port of [Ship of Harkinian](https://github.com/HarbourMasters/Shipwright) 9.2.3
"Ackbar" to the [DragonBox Pyra](https://pyra-handheld.com/) handheld. The optimizations target
the Pyra, so most of the work isn't upstreamable. Use
[upstream's releases](https://github.com/HarbourMasters/Shipwright/releases) on any other platform.

**Do not take problems with this port to the Ship of Harkinian Discord or issue tracker.** They do
not support it. Open an issue here instead.

The port spans three repositories:

| Repository | What it holds |
|---|---|
| **Shipwright-pyra** | The game: the GLES2 port, Pyra defaults, performance work and save safety. Branch `feature/pyra-port`. |
| [libultraship-pyra](https://github.com/daniel-mcdonough/libultraship-pyra) | The engine library, as a submodule: the GLES2 renderer, the GL render thread, config-file safety. Branch `feature/gles2-pyra`. |
| [dragonbox-pyra](https://github.com/daniel-mcdonough/dragonbox-pyra) | Optional. The OS side: the `pyra-soh` launcher and the trixie image fixes (Xorg, GPU start-up, controls, the SGX descriptor fix, sound). |

## What you get

- **A steady 30 fps with the CPU locked at 750 MHz.** OpenGL work has been split out and now runs
  on a second core. This lowers per-core load, which lets the Pyra run at a lower clock.
- **Settings tuned for the Pyra on first launch.** It renders at native resolution (1.0×), the frame rate is capped at 30,
  VSync is off, MSAA is off (GLES2 has none), textures use bilinear filtering, and the game starts
  fullscreen at the panel's 1280×720. These are written only when the setting is missing, so you can
  change them in the game menu.
- **Faster rendering with no visual change.** Draw calls, asset lookups, frame interpolation and GL
  state handling were each reworked.
- **Saves you can trust.** Every save is written to a temporary file, read back and compared, synced
  to the SD card and only then swapped in. `global.sav` and `shipofharkinian.json` used to be written
  straight over the live file. If a save fails, the game says so on screen and the previous save is
  untouched. This was discovered when the test harness kept losing its save.
- **A clean quit.** Alt+F4, SIGTERM and Ctrl+C now save and exit in a second or two. Before, quitting
  crashed and SIGTERM hung.
- Everything else is Ship of Harkinian 9.2.3: enhancements, randomizer, mods.

## Measured performance on the Pyra

Measured on a Pyra at a 750 MHz clock against a stock build. The stock build is the same
GLES2 port with none of this fork's performance work. Each test froze the camera at a fixed spot and
alternated launches of the two builds. Every run had a thermal soak and a pinned CPU clock. The full
method and raw data are in [report 12](docs/pyra/12-stock-vs-optimised.md).

| | Market Day (busiest scene) | Hyrule Field |
|---|---|---|
| **Out of the box**: each build at its own default settings, frame cap on | Stock: **13.3 fps**, short of its own 20 fps cap, so the game runs at about ⅔ speed<br>This port: **30 fps**, at its cap | Stock: **18.1 fps**, short of 20<br>This port: **30 fps**, at its cap |
| **Same settings in both builds**, uncapped | 18.3 → **52.3 fps** (2.9× faster)<br>frame time 54.6 → 19.1 ms, **−65%** | 27.2 → **73.9 fps** (2.7× faster)<br>frame time 36.7 → 13.5 ms, **−63%** |
| CPU time per frame, same settings | **−41%** | **−35%** |

A second test flipped every performance switch inside one build, at three scenes and two clocks.
Frame time fell by 64–67% in all six cases (Market, Hyrule Field and Kokiri Forest, at 750 and
1250 MHz). With the texture filter held at upstream's three-point setting in both arms, it still fell
by 43–62%. The filter change accounts for the rest.

How to read these numbers:
- Every effect is many times larger than the noise. Two launches of the same build differed by at
  most 2.9% at the Market and 1.3% at Hyrule Field. The smallest t-statistic in any test was 86.
- The uncapped fps are from a frozen frame. They show how much spare time each frame has, not the
  frame rate you see in play, which the cap holds at 30.

See [Architectural changes](#architectural-changes-and-what-they-bought) for what each change contributes.

## Getting started

You need your own legally dumped ROM ([supported versions](docs/supportedHashes.json)). None of the
packages contain the PowerVR driver. They use the copy already installed on your Pyra at
`/opt/omap5-sgx-ddk-um-linux/lib`. There are three ways to install:

| Package | Runs on | Install | Saves and config |
|---|---|---|---|
| **DBP** `soh-pyra_<version>.dbp` | Stock bookworm and trixie | Copy into `/dragonbox/packages` (or the Pyra app store, once it is published there) | `/dragonbox/appdata/soh-pyra` |
| **.deb** `soh-pyra_<version>_armhf.deb` | Trixie only | `sudo apt install ./soh-pyra_<version>_armhf.deb`; apt pulls in the libraries | `~/.local/share/soh` |
| **Archive** `soh-pyra.tar.gz` | Trixie only | By hand, steps below | The folder you unpack it to |

The DBP and the .deb are built by `scripts/pyra/package-dbp.sh` and `scripts/pyra/package.sh`
([TESTING.md §8](docs/pyra/TESTING.md)). They are not attached to a release yet. The archive comes
from the `pyra` workflow (on the Releases page for `pyra-v*` tags, or as a CI artifact). The two
packages keep separate saves.

**The DBP** carries the libraries trixie lacks and its own copy of the SGX descriptor fix (below),
so it needs none of the trixie preparation. It has been checked on trixie. A check on the stock
bookworm card is still owed. On first launch, put your ROM in `/dragonbox/appdata/soh-pyra` and the
game offers to make `oot.o2r` from it, or pick the ROM when it asks. Start it from the menu. Neither
package pins the CPU at 750 MHz the way `pyra-soh` does (step 5).

**The .deb and the archive** need the trixie preparation in step 1. The .deb replaces steps 2 to 4:
start it from the menu or as `soh`.

1. **Prepare the Pyra.** The trixie builds need Debian 13 (trixie) with a working desktop and GPU.
   The stock bookworm image cannot run them, because they are built against trixie's libraries (use
   the DBP there). The official trixie image needs some fixes first, and
   [dragonbox-pyra](https://github.com/daniel-mcdonough/dragonbox-pyra) applies all of them. Its
   `docs/fixes.md` explains the numbered fixes. The descriptor fix is explained in this repository,
   in [report 10 §10.7](docs/pyra/10-save-file-corruption.md). The game itself does not depend on
   dragonbox-pyra.

   Required:
   - **A desktop that starts.** Xorg on the trixie image crashes at startup. dragonbox-pyra fix 4
     turns off GLX, which the game does not use.
   - **The GPU on every boot.** The driver's start-up races the GPU probe and loses on about half of
     boots. Every GL program then fails with `PVR:(Error): Couldn't connect to services`. Fix 11
     (`pyra-sgx-init.sh`) removes the race. Without it, run
     `sudo /opt/omap5-sgx-ddk-um-linux/bin/pvrsrvctl --start --no-module` after each boot that
     fails.
   - **Controls.** Trixie's `funkeymonkey-pyrainput` package leaves out its systemd unit, so the
     nubs and buttons are dead. Without fix 3, only the keyboard works.

   Strongly recommended:
   - **The SGX descriptor fix** (`pyra-wsegl-fdfix.sh`). The driver's X11 layer closes a file
     descriptor it no longer owns, and whatever file reuses that number loses it. That corrupts the
     game's log in nearly every run, and once it hit a save file. The game's checked saves catch
     some of this, not all of it.
   - **Sound** (fix 9). The image ships with the audio outputs switched off.

   Optional: `pyra-soh` (see step 5) and the thermal and charging fixes.
2. **Install the runtime libraries.** On the Pyra, run:
   ```sh
   sudo apt install libsdl2-2.0-0 libzip5 libtinyxml2-11 libspdlog1.15 libfmt10 \
       libogg0 libvorbisfile3 libopusfile0 libpng16-16t64
   ```
   If the game fails with `error while loading shared libraries`, one of these is missing.
3. **Get the game.** Download `soh-pyra.tar.gz`, or build it yourself (below). The archive holds
   `soh.elf`, `soh.o2r` and the extractor's `assets/` folder.
4. **Add your ROM.** Unpack the archive to `~/soh-pyra` on the Pyra and put your ROM in the same
   folder. On first launch the game asks to make `oot.o2r` from it. This takes about 2.5 minutes.
   If you use `pyra-soh`, you need a version with the first-launch check (commit `9c24c9a` or
   later). Older versions refuse to start without `oot.o2r`.
5. **Start the game** with `pyra-soh` from dragonbox-pyra, or by hand. The launcher points SDL at the
   SGX driver, starts the game from its own directory (where the game looks for saves and config)
   and pins the CPU at 750 MHz, which is the clock the 30 fps figures were measured at. To launch
   by hand, run `cd ~/soh-pyra && ./soh.elf` from a logged-in desktop session (over ssh, add
   `DISPLAY=:0`). The game points SDL at the SGX driver itself.

**Building it yourself.** You need an x86_64 Linux PC with Docker.
1. **Get the GPU driver for linking.** The linker needs the driver's `libGLESv2.so.1`. Extract the
   stock `omap5-sgx-ddk-um-linux` armhf `.deb` so that `~/.cache/pyra-ddk/lib` exists, or set
   `PYRA_DDK` to another location. Use the package, not a copy taken from a Pyra. An installed copy
   is not guaranteed to match the package: the one on the test Pyra has a different
   `libsrv_um.so`. The driver is only used at link time and does not end up in the build.
2. **Cross-build the game** (`git clone --recursive`, then):
   ```sh
   ./scripts/pyra/build.sh image      # build the cross-compile container
   ./scripts/pyra/build.sh configure
   ./scripts/pyra/build.sh build      # -> build-pyra/soh/soh.elf
   ```
3. **Make `soh.o2r`.** ZAPD cannot run inside the cross build, so make a normal desktop build of
   this same branch (see [docs/BUILDING.md](docs/BUILDING.md)) and run
   `cmake --build build-cmake --target GenerateSohOtr`. It must come from this branch, because it
   carries this port's shaders.
4. **Assemble `~/soh-pyra`.** Copy in `soh.elf` and `soh.o2r`, plus the contents of
   `soh/assets/extractor/` as `assets/` and `soh/assets/xml/` as `assets/xml/`.

To run the same build in CI on a fork, set the repository variables `PYRA_DDK_DEB_URL` and
`PYRA_DDK_DEB_SHA256` to point at the stock driver `.deb` (see `.github/workflows/pyra.yml`).

Controls are upstream's standard gamepad mapping. The Pyra's nubs and buttons reach the game as an
SDL gamepad through `pyrainput`. Rebind them in the in-game input editor.

**Known limitations:**
- There is no MSAA.
- On GLES2 the depth buffer cannot be read back, so lens flare and light glows are not hidden behind
  walls.
- Textures that mirror in one direction and clamp in the other fall back to mirroring in both.
- Closing the window from outside (for example `xdotool windowclose`) still hangs the game. Use
  Alt+F4.
- Audio runs at the game's native 32 kHz through PulseAudio. 44.1 kHz was measured and was slower.

## Architectural changes and what they bought

Every number below is a change in Ship of Harkinian or libultraship alone. Each was measured by an
A/B benchmark built into the game: with the camera frozen at a fixed spot (Market Day, Hyrule Field
or Kokiri Forest), both versions alternate in one process, seconds apart, at a fixed CPU clock. The
OS, kernel, driver, temperature and clock are therefore the same in both, so OS-side work (driver
fixes, undervolt, thermal tuning) is excluded. "Real play" rows come from the same A/B run during
normal play.

**The whole fork, measured at once** ([report 12](docs/pyra/12-stock-vs-optimised.md)): every switch below
set to its upstream value against the shipped defaults, in one process, frozen camera, uncapped, at
640×360. Frame time per frame, 6 pairs per cell:

| Clock | Market | Hyrule Field | Kokiri Forest |
|---|---|---|---|
| **750 MHz** (shipped) | 59.0 → 21.4 ms, **−64%** (16.9 → 46.8 fps), t −121, MDE 1.4% | 39.9 → 14.2 ms, **−65%** (25.1 → 70.6 fps), t −138, MDE 1.2% | 54.5 → 18.2 ms, **−67%** (18.4 → 55.0 fps), t −115, MDE 1.5% |
| **1250 MHz** | 42.0 → 14.4 ms, **−66%** (23.8 → 69.7 fps), t −105, MDE 1.6% | 29.4 → 10.7 ms, **−64%** (34.0 → 93.7 fps), t −122, MDE 1.3% | 40.0 → 13.4 ms, **−67%** (25.0 → 74.9 fps), t −195, MDE 0.9% |
| 750 MHz, three-point filtering in both | −62% (17.0 → 44.6 fps) | −53% (25.3 → 53.7 fps) | −61% (18.3 → 47.4 fps) |
| 1250 MHz, three-point filtering in both | −58% (24.0 → 56.8 fps) | −43% (34.1 → 59.8 fps) | −57% (25.1 → 57.9 fps) |

The first table's absolute figures come from a benchmark build whose counters cost both arms 8-11%;
its percentages hold (the second table confirms them), and the second table's absolutes have no counters.

Against a separately built stock binary (the GLES2 port and nothing else; [report 12 §12.6](docs/pyra/12-stock-vs-optimised.md)),
at 750 MHz, launches alternated:

| | Market | Hyrule Field |
|---|---|---|
| Same menu settings, uncapped | 18.3 → 52.3 fps, **−65%** frame time, t −330 | 27.2 → 73.9 fps, **−63%**, t −240 |
| Out of the box: stock at upstream settings (1.0×, 20 fps cap, VSync, three-point) against shipped, both capped | 13.3 fps (short of its 20 fps cap) → **30 fps** | 18.1 fps (short of 20) → **30 fps** |

The launch-to-launch noise floor was 2.9% at the Market and 1.3% at Hyrule Field.

In practice: at the shipped 750 MHz clock, stock settings draw the busiest scenes at 17-18 fps, under
the 30 fps cap, so the game would run slow. This port draws them at 47-55 fps and holds the cap with
room to spare. The fps are uncapped figures from a frozen frame, not what you see in play, and the first
table's arms are this build with its switches flipped; the stock binary above agrees with it within two
points (report 12 has the caveats). An earlier three-change chain (33.4 → 23.8 ms at the
Market, 1250 MHz) understated the total by about half.

The per-change rows below each answer a different question, one change against that day's baseline.
They measure different things (frame time, render-thread CPU, window CPU), so **do not add them up**.

| Change | Why | Measured gain |
|---|---|---|
| **GLES2 renderer** in libultraship (`USE_OPENGLES2`) | The SGX544 only speaks OpenGL ES 2.0; upstream's renderer targets desktop GL and GLES 3 | Makes it run at all. Not a speed change |
| **GL render thread** (`RenderThread 2`): renderer calls are recorded and replayed on a GL thread on the second core | The game and GL driver shared one core | Frame time −28% at Market (~34 → 47 fps), −33% at Hyrule Field, at 750 MHz. In real play, frames over 40 ms went from 4.3% to 1.6%. Uses ~10% more total CPU across both cores |
| **Client-side vertex arrays** (`LeanGLState`), replacing a `glBufferData` upload per draw | Buffer uploads are slow on this driver | Frame time −13.4% Market (36.3 → 42.0 fps), −7.3% Field. Real play −13.6% render CPU, Kokiri −20% |
| **Per-frame asset-lookup cache** (`LeanResLookup`) | About 418 resource lookups per frame, each hashing a path | Frame time −12.1% Market, −14.6% Field. Real play −11.7% |
| **Arena-allocated interpolation recording** (`LeanInterp`, `LeanInterpMap`) | Building the frame-interpolation tree cost 2.15 ms | Render CPU −8.0% Market (+0.9% more from moving the map instead of copying it), −2.7% Field. Real play −8.1% |
| **Exact cache of the game's own path lookups** (`LeanGameLookup`) | Repeated string building and hashing | −7.3% Market, −4.4% Field. Real play −5.6% |
| **Grouping opaque draws by shader and texture** (`LeanGroup`, `LeanTexReuse`) | Every program or texture switch flushes a batch | Draws per frame 261 → 145. Window CPU −5.8% and −1.1% |
| **Simpler colour-combiner shaders** (`ShaderOpts 3`): drop a no-op wrap, pass sizes as `vec2` | Fragment ALU is scarce on the SGX | Frame time −4.9% Market (29.9 → 31.4 fps), −4.6% Field |
| **Bilinear texture filtering by default** instead of three-point | Three-point costs three fetches plus ALU per pixel in the shader; on this content bilinear looks the same at 3× zoom | With the rest of the fork on: −19 to −36% frame time at 1250 MHz, −5 to −24% at 750 MHz, depending on the scene (report 12 §12.3, read across runs). Largest at Hyrule Field |
| **Allocation-free hot paths** (`LeanTexLoad`, `LeanCVar`, `LeanGeom`, `LeanCosmetics`) | Heap allocations per frame | −1% to −5% each. Allocations per frame 3,202 → 178 across these and the caches above |
| **Blend off for the present pass** (`LeanPresent`) | The final full-screen blit does not need blending | −0.32 ms of GPU time per frame (−14% of that pass) |
| ~~**640×360 internal resolution** by default~~ (dropped 2026-11-29) | Halving each axis quarters the pixels the GPU fills | Was ~+75% fps against 1280×720 before the GL thread. Since then 1280×720 costs no measurable missed frames in real play at 750 MHz, so the default is native again (report 8 §8.56) |
| **Verified, synced saves** (SaveManager, libultraship `Config::Save`) | Saves were being silently corrupted, and `global.sav` was written over the live file | Safety, not speed. A full save with both syncs takes 38 ms |

Every Lean change is a `gSettings.Lean*` setting, on by default. Set it to 0 in
`shipofharkinian.json` to compare. The method, every measurement and the ideas that were tried and
dropped are in [docs/pyra/](docs/pyra/README.md). Start with
[08-optimisation-opportunities.md](docs/pyra/08-optimisation-opportunities.md) and
[11-two-core-render.md](docs/pyra/11-two-core-render.md).

---

# Upstream Ship of Harkinian

The rest of this README is upstream's, lightly trimmed. The links below point to the upstream project.

- Website: https://www.shipofharkinian.com/
- Discord: https://discord.com/invite/shipofharkinian (upstream support; not for this port)

The Ship does not include any copyrighted assets. You are required to provide a supported copy of the
game, and we do not condone piracy.

# Configuration

### Default keyboard configuration
| N64 | A | B | Z | Start | Analog stick | C buttons | D-Pad |
| - | - | - | - | - | - | - | - |
| Keyboard | X | C | Z | Space | WASD | Arrow keys | TFGH |

### Other shortcuts
| Keys | Action |
| - | - |
| ESC | Toggle menu |
| F2 | Toggle capture mouse input |
| F5 | Save state |
| F6 | Change state |
| F7 | Load state |
| F9 | Toggle Text-to-Speech (Windows and Mac only) |
| F11 | Fullscreen |
| Tab | Toggle Alternate assets |
| Ctrl+R | Reset |

# Project Overview
Ship of Harkinian (SOH) is built atop a custom library dubbed libultraship (LUS). Back in the N64 days, there was an SDK distributed to developers named libultra; LUS is designed to mimic the functionality of libultra on modern hardware. In addition, we are dependant on the source code provided by the OOT decompilation project.

In order for the game to function, you will require a **legally acquired** ROM for Ocarina of Time. Click [here](https://ship.equipment/) to check the compatibility of your specific rom. Any copyrighted assets are extracted from the ROM and reformatted as a .o2r archive file which the code uses.

### Graphics Backends
Currently, there are three rendering APIs supported: DirectX11 (Windows), OpenGL (all platforms), and Metal (MacOS). You can change which API to use in the `Settings` menu of the menubar, which requires a restart.  If you're having an issue with crashing, you can change the API in the `shipofharkinian.json` file by finding the line `gfxbackend:""` and changing the value to `sdl` for OpenGL. DirectX 11 is the default on Windows.

# Custom Assets

Custom assets are packed in `.otr` archive files. To use custom assets, place them in the `mods` folder.

If you're interested in creating and/or packing your own custom asset `.otr` files, check out the following tools:
* [**retro - OTR generator**](https://github.com/HarbourMasters64/retro)
* [**fast64 - Blender plugin**](https://github.com/HarbourMasters/fast64)

# Development
### Building

If you want to manually compile SoH, please consult the [building instructions](docs/BUILDING.md).

### Playtesting
If you want to playtest a continuous integration build, you can find them at the links below. Keep in mind that these are for playtesting only, and you will likely encounter bugs and possibly crashes. 

* [Windows](https://nightly.link/HarbourMasters/Shipwright/workflows/generate-builds/develop/soh-windows.zip)
* [macOS](https://nightly.link/HarbourMasters/Shipwright/workflows/generate-builds/develop/soh-mac.zip)
* [Linux](https://nightly.link/HarbourMasters/Shipwright/workflows/generate-builds/develop/soh-linux.zip)

### Further Reading
More detailed documentation can be found in the 'docs' directory, including the aforementioned [building instructions](docs/BUILDING.md).

* [Credits](docs/CREDITS.md)
* [Custom Music](docs/CUSTOM_MUSIC.md)
* [Controller Mapping](docs/GAME_CONTROLLER_DB.md)
* [Modding](docs/MODDING.md)
* [Versioning](docs/VERSIONING.md)

<a href="https://github.com/Kenix3/libultraship/">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/poweredbylus.darkmode.png">
    <img alt="Powered by libultraship" src="./docs/poweredbylus.lightmode.png">
  </picture>
</a>
