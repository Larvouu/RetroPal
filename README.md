<div align="center">
  <img src="docs/readme/icon.png" alt="Retro Pal" width="160">
  <h1>Retro Pal</h1>
  <p><strong>Thirteen consoles in one app, for iPhone, iPad and iPhone Duo.</strong></p>
  <p>
    <a href="https://apps.apple.com/app/id6769407672"><img src="https://img.shields.io/itunes/v/6769407672?style=flat-square&label=App%20Store&color=1f6feb" alt="App Store version"></a>
    <img src="https://img.shields.io/badge/iOS-16%2B-111827?style=flat-square" alt="iOS 16 or later">
    <img src="https://img.shields.io/badge/devices-iPhone%20%C2%B7%20iPad%20%C2%B7%20iPhone%20Duo-111827?style=flat-square" alt="iPhone, iPad and iPhone Duo">
    <img src="https://img.shields.io/badge/languages-15-111827?style=flat-square" alt="Fifteen languages">
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-2f855a?style=flat-square" alt="License: GPL-3.0"></a>
  </p>
</div>

Retro Pal plays your Game Boy, Game Boy Color, Game Boy Advance, Nintendo DS,
Nintendo 3DS, NES, Super Nintendo, PlayStation, Nintendo 64, Mega Drive /
Genesis, Master System, Game Gear and PSP games, on iPhone, iPad and iPhone
Duo. It runs fully offline, has no ads, and is written in SwiftUI, UIKit and
Metal on top of eight open-source emulation cores.

This repository is the complete source of the App Store app, Pro features
included, published under the GPL-3.0 with every release.

> **No games included.** Retro Pal ships no games, BIOS files or console keys.
> Play the games you own.

<p align="center">
  <img src="docs/readme/screenshots.webp" alt="Retro Pal on iPhone: thirteen consoles, no ads and offline, on a TV with a controller, RetroAchievements, console skins, save import" width="100%">
</p>

## Download

<p align="center">
  <a href="https://apps.apple.com/app/id6769407672"><img src="docs/readme/app-store-badge.svg" alt="Download on the App Store" height="54"></a>
</p>

Free to play, with an optional Pro tier (a one-time purchase or a
subscription) for extra features, marked **Pro** below. No account, no ads.

## Supported systems

| System | Core | Files |
|---|---|---|
| Game Boy | [mGBA](https://mgba.io) | `.gb` |
| Game Boy Color | [mGBA](https://mgba.io) | `.gbc` |
| Game Boy Advance | [mGBA](https://mgba.io) | `.gba` |
| Nintendo DS | [melonDS](https://melonds.kuribo64.net) | `.nds` |
| Nintendo 3DS | [Azahar](https://github.com/azahar-emu/azahar) | `.3ds` `.cci` `.cxi` `.3dsx` (decrypted games only) |
| NES | [MesenCE](https://github.com/nesdev-org/MesenCE) | `.nes` |
| Super Nintendo | [MesenCE](https://github.com/nesdev-org/MesenCE) | `.sfc` `.smc` |
| Master System | [MesenCE](https://github.com/nesdev-org/MesenCE) | `.sms` |
| Game Gear | [MesenCE](https://github.com/nesdev-org/MesenCE) | `.gg` |
| PlayStation | [PCSX-ReARMed](https://github.com/libretro/pcsx_rearmed) | `.chd` `.pbp` `.iso` `.bin` `.img` `.mdf` `.cbn`, a `.cue` / `.toc` / `.ccd` with its files, a `.m3u` for several discs |
| Nintendo 64 | [Mupen64Plus-Next](https://github.com/libretro/mupen64plus-libretro-nx) | `.z64` `.n64` `.v64` |
| Mega Drive / Genesis | [BlastEm](https://www.retrodev.com/repos/blastem) | `.md` `.gen` `.smd` `.bin` |
| PSP | [PPSSPP](https://github.com/hrydgard/ppsspp) | `.iso` `.cso` `.chd` `.pbp` |

Games can also come inside a `.zip`, `.7z`, `.rar`, `.tar`, `.tar.gz`,
`.tar.xz`, `.gz` or `.xz` archive, and open straight from the Files app or
AirDrop.

## Features

| Feature | What it does |
|---|---|
| **Saves** | In-game saves, an automatic save state, and two save-state slots with a preview (five with Pro). Saves sync through your own iCloud. |
| **Save import** | Bring `.sav`, `.srm` and `.mcd` saves from another emulator and pick up where you left off. |
| **Rewind** | Five seconds back on every console (up to thirty with Pro). |
| **Speed** | A fast-forward button on the console: one tap goes from 1× to 1.5×. With Pro, every speed from 0.25× to 4×, and a long press picks the two the button switches between. |
| **Controllers** | Xbox, PlayStation and MFi controllers over Bluetooth or USB-C, up to four players, and the whole app can be driven with one. With Pro, remap a controller's buttons. |
| **Touch controls** | Portrait and landscape on every console. With Pro, move, resize, fade or hide every button and the screens, or take the ready-made Retro Pal layout on iPhone. |
| **iPhone Duo** | All thirteen consoles on both screens, the outer one and the large inner one, upright or on its side. |
| **Console skins** | A look for each of the thirteen consoles, import and share skins, and create your own with Pro. |
| **RetroAchievements** | Sign in to earn achievements, on every console but the 3DS. |
| **Cheats** (Pro) | GameShark, CodeBreaker, Action Replay, Action Replay DS, Game Genie, Pro Action Replay, CWCheat and Gateway. |
| **Video filters** (Pro) | CRT, LCD grid, dot matrix and more, per game. |
| **On a TV** (Pro) | AirPlay or a cable, with a controller in your hands. |
| **Sharing** | Screenshot cards and gameplay clips dressed like the console, your play story and a year in review. |
| **Widget** | Your games on the Home Screen as their box art, one tap to play. |
| **Languages** | English, French, German, Spanish (Spain and Mexico), Italian, Dutch, Polish, Portuguese (Portugal and Brazil), Swedish, Romanian, Japanese, Korean and Traditional Chinese. |

## Building

Requires a Mac with Xcode (iOS 16 or later), CMake and Python 3.

```bash
git submodule update --init                      # fetch the cores (not --recursive:
                                                 # PCSX-ReARMed's only submodule is an SDL
                                                 # frontend this build never compiles)
cd Vendor/melonds-ios && ./build.sh && cd ../..  # melonDS
cd Vendor/mesen-ios && ./build.sh && cd ../..    # MesenCE
cd Vendor/pcsx-ios   && ./build.sh && cd ../..   # PCSX-ReARMed
cd Vendor/moltenvk-ios && ./build.sh && cd ../.. # MoltenVK (release of the pinned tag)
cd Vendor/n64-ios    && ./build.sh && cd ../..   # Mupen64Plus-Next
cd Vendor/blastem-ios && ./build.sh && cd ../..  # BlastEm
cd Vendor/ppsspp-ios && ./build.sh && cd ../..   # PPSSPP and its assets
                                                 # (fetches PPSSPP's own submodules itself)
cd Vendor/azahar-ios && ./build.sh && cd ../..   # Azahar
                                                 # (fetches Azahar's own submodules itself)
cd Vendor/archive-ios && ./build.sh && cd ../..  # libarchive + liblzma (archive import)
open EmulateurGBA.xcodeproj                      # then build on a device
```

After a `git pull` that adds a core, run `git submodule update --init` again.
RetroAchievements support comes from `Vendor/rcheevos`, a local Swift package
the project already references: no separate step.

## Repository layout

| Path | What it holds |
|---|---|
| `EmulateurGBA/` | The app: SwiftUI and UIKit screens, the Metal renderer, input, saves, the core bridges |
| `RetroPalWidget/` | The Home Screen widget |
| `Vendor/<core>/` | The emulation cores, pinned to their upstream commits |
| `Vendor/<core>-ios/` | Each core's iOS build script, and its patches where it has any |
| `Tools/` | Scripts that build the app's data files (box art and cheat indexes, name tables) and benchmarks |

## License

Retro Pal is released under the **GNU General Public License v3.0**. See
[`LICENSE`](LICENSE) for the full text. The software is provided without any
warranty.

It uses eight emulation cores. Seven are included as git submodules pinned to
their upstream commits; BlastEm, whose upstream is a Mercurial repository, is
included as plain source in [`Vendor/blastem/`](Vendor/blastem), exactly as
upstream's archive of the pinned revision ships it (its `.hg_archival.txt`
names the revision):

- **mGBA** (Game Boy, Game Boy Color, Game Boy Advance): Mozilla Public License 2.0
- **melonDS** (Nintendo DS): GNU General Public License v3.0
- **MesenCE** (Super Nintendo, NES, Master System, Game Gear): GNU General Public License v3.0
- **PCSX-ReARMed** (PlayStation): GNU General Public License v2.0 or later
- **Mupen64Plus-Next** (Nintendo 64): GNU General Public License v2.0 or later,
  built with the cxd4 signal processor (CC0) and the ParaLLEl-RDP renderer (MIT),
  which draws through **MoltenVK** (Apache License 2.0), also a pinned submodule
- **BlastEm** (Mega Drive / Genesis): GNU General Public License v3.0 or later
- **PPSSPP** (PSP): GNU General Public License v2.0 or later, its own libretro
  port, drawing through MoltenVK as Mupen64Plus-Next does
- **Azahar** (Nintendo 3DS): GNU General Public License v3.0 or later, its own
  libretro core, drawing through MoltenVK as well; built with no console keys,
  so it plays decrypted games only

mGBA and PCSX-ReARMed are built from unmodified upstream sources. melonDS,
MesenCE, Mupen64Plus-Next, BlastEm, PPSSPP and Azahar carry changes of ours,
which are not applied to their sources but kept beside them as patch files, in
[`Vendor/melonds-ios/patches/`](Vendor/melonds-ios/patches),
[`Vendor/mesen-ios/patches/`](Vendor/mesen-ios/patches),
[`Vendor/n64-ios/patches/`](Vendor/n64-ios/patches),
[`Vendor/blastem-ios/patches/`](Vendor/blastem-ios/patches),
[`Vendor/ppsspp-ios/patches/`](Vendor/ppsspp-ios/patches) and
[`Vendor/azahar-ios/patches/`](Vendor/azahar-ios/patches), and applied by
their build scripts before compiling (BlastEm's to a copy of its source).
Mupen64Plus-Next's build leaves out the renderers and processors whose licences
cannot ship in this app (GLideN64, angrylion) and its recompiler. The upstream
commits plus those patches are exactly what the shipped binary is built from.

Beside the cores, two pinned submodules are used unmodified for importing games
from archives other than .zip, and RetroAchievements support is included as
source:

- **libarchive**: BSD 2-Clause License
- **liblzma** (XZ Utils): BSD Zero Clause License (0BSD)
- **rcheevos** (RetroAchievements): MIT License

Every component compiled into the app is listed with its licence text in the
app, under Settings, Legal Notice & Licenses.

The Retro Pal name, logo and visual identity are not covered by the GPL and
remain reserved. Retro Pal is not affiliated with Nintendo, Sony or Sega; their
console names are used only to say which games the app plays.

## Contact

Website: [retropal.fr](https://retropal.fr/en) ·
Support: [retropal.fr/en/support](https://retropal.fr/en/support) ·
Bugs: [GitHub issues](https://github.com/Larvouu/RetroPal/issues)
