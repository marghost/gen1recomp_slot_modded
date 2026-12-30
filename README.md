# gen1recomp_slot_modded

**Mods and optimisations for [gen1recomp](https://github.com/bryanthaboi/gen1recomp), made for the Anbernic RG35XXSP and its 3.5" 640×480 screen.**

Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC (https://github.com/bryanthaboi/gen1recomp)

This **unofficial** add-on pack brings save states, a new skin made to integrate seamlessly to Slot., a pause menu, 3D battles and more, built and tested on the RG35XXSP running [slot_modded](https://github.com/marghost/slot_modded).

> [!IMPORTANT]
> **This pack needs [slot_modded](https://github.com/marghost/slot_modded), marghost's fork of slot.** gen1recomp runs on the RG35XXSP as a PortMaster port, and the original slot can't run ports. slot_modded adds the PortMaster integration this pack depends on.
>
> Already on the original slot? Switching takes one copy from your computer, and your games, saves and settings stay: see [slot_modded's update steps](https://github.com/marghost/slot_modded#update-from-an-older-slot-or-slot_modded).

> [!TIP]
> **New: install in one press.** On slot_modded v1.16.2-mod.5.0 or newer, press **A** on the **Get gen1recomp** cart on the Ports shelf: it downloads gen1recomp, this pack and SuperVoxel69 over Wi-Fi, then lets you pick the Pokémon games on your card. No computer needed. See [One-press install](#one-press-install).

[Install](#install) · [Features](#features) · [Buttons](#buttons) · [Changelog](CHANGELOG.md) · [Releases](https://github.com/marghost/gen1recomp_slot_modded/releases/latest)

<p align="center">
<img src="docs/screenshots/shelf.png" width="45%" alt="The game shelf: one big cart per imported game, with battery and clock on top">
<img src="docs/screenshots/battle-3d.png" width="45%" alt="A battle against a wild Rattata drawn in the 3D voxel map with FireRed sprites, the HP boxes and menus in the corners">
</p>

# Made for the RG35XXSP

Every screen this pack adds is drawn for the RG35XXSP's 640×480 screen and checked on the device itself:

| What | How it fits the RG35XXSP |
|---|---|
| Game shelf, pause menu, button cheat sheet | Laid out at 640×480 with slot's own carts, fonts and button bar, so gen1recomp looks like the rest of the console |
| 3D battles | The HP boxes and menus move to the corners, so the 3D world fills the 4:3 screen instead of hiding behind them |
| Bezels | The GBC bezel is cut for 640×480; GBA games use slot's own AGS-102 (GBA SP) frame |
| Speed | Settings picked by playing on the H700 chip: PERFORMANCE HIGH with tilt 2, SuperVoxel69 at MEDIUM, 3D battles with a slow DRIFT camera |
| Buttons | A/B fixed for slot, MENU opens the pause menu, SELECT + R2 / L2 for save states |

Other handhelds and firmwares are not tested. Most mods are plain gen1recomp mods and should run anywhere, but the shelf, Wi-Fi and button fixes are made for slot.

# Features

Three kinds of changes are implemented:

- 🧩 **Mods**: gen1recomp mods. Switch them on or off in **START → MODS** (then **APPLY & RESTART**). Mods with settings also have their own section at the bottom of **START → OPTION**.
- 🔧 **Engine add-on**: new code in gen1recomp itself.
- 🎮 **Console setup**: changes to the launch script, for Slot. on the RG35XXSP.

| Feature | Type | Settings in START → OPTION | Red / Blue / Yellow | Gold / Silver / Crystal | FireRed and other GBA games |
|---|---|---|:-:|:-:|:-:|
| [Save states](#-save-states) | 🧩 Mod | – | ✅ | ✅ | ✅ |
| [3D battles](#-3d-battles) | 🧩 Mod | **SV69 3D BATTLES** | ✅ | – | – |
| [Battery and bezel](#-battery-and-bezel) | 🧩 Mod | **BATTERY AND BEZEL** | ✅ | ✅ | ✅ (AGS-102 frame) |
| [Fast-forward badge](#-fast-forward-badge) | 🧩 Mod | **FAST-FWD BADGE** | ✅ | ✅ | ✅ |
| [RG35XXSP presets](#-rg35xxsp-presets) | 🧩 Mod | – | ✅ | ✅ | – |
| [GAMES page](#-games-page) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Game shelf](#-game-shelf) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Game carts](#-game-carts) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Pause menu and cheat sheet](#-pause-menu-and-button-cheat-sheet) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Mod sections in OPTION](#-mod-sections-in-option) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Quick resume](#-quick-resume) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Screenshots](#-screenshots) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [Voxel defaults](#-voxel-defaults) | 🔧 Engine add-on | – | ✅ | ✅ | ✅ |
| [A/B button fix](#-ab-button-fix) | 🎮 Console setup | – | ✅ | ✅ | ✅ |
| [Wi-Fi on demand](#-wi-fi-on-demand) | 🎮 Console setup | – | ✅ | ✅ | ✅ |
| [Updater off](#-updater-off) | 🎮 Console setup | – | ✅ | ✅ | ✅ |
| [Ports shelf cart](#-ports-shelf-cart) | 🎮 Console setup | – | ✅ | ✅ | ✅ |

In the option tables below, the default choice is in **bold**.

## 🧩 Save states

`mods/quick_state` (**Quick State**) · every game

Save the exact moment you're at and come back to it, like an emulator's save states. Your normal in-game SAVE is never touched.

**How to open:** no settings. Use it with **SELECT + R2 / SELECT + L2**, or from the pause menu: short press **MENU → SAVE STATE / LOAD STATE**. Switch the mod on or off in **START → MODS → Quick State**.

| | |
|---|---|
| Slots | 4 slots per game, plus an **AUTO** slot |
| AUTO slot | Saved by itself when you enter a new place, after each battle and when you quit |
| Save / load | **SELECT + R2** saves, **SELECT + L2** loads (the slot you used last). **MENU → SAVE STATE / LOAD STATE** lists every slot with its place and time, and asks before overwriting one |
| Battles | Save at the FIGHT / PKMN / PACK / RUN menu, throw a ball, load and try again. Every load rolls new dice, so a missed ball can hit next time. Gold/Silver/Crystal and the GBA games keep one battle state until that battle ends |
| On start | After CONTINUE, the newest state loads by itself when it is newer than your save |
| Not allowed | While walking, or with a menu, text or script running: a message says why. Battle Tower/Frontier, contests, Safari, link and tutorial battles are left out |

<p align="center">
<img src="docs/screenshots/save-slots.png" width="60%" alt="The SAVE STATE list: four slots and AUTO, each with a place name and a date">
</p>

## 🧩 3D battles

`mods/sv69_battle` (**SV69 3D Battles**) · Red, Blue, Yellow · needs [SuperVoxel69](#5-add-supervoxel69-on-a-computer)

With SuperVoxel69's 3D world on, battles happen **in the 3D map where you are standing** instead of on a white field. The battle itself is the original one: same moves, same text, same rules.

**How to open:** **START → OPTION → SV69 3D BATTLES** (at the bottom of the list), then **LEFT / RIGHT** to change a row and **B** to go back. Changes apply at the next battle.

| Option | Choices | What it does |
|---|---|---|
| 3D BATTLE | STILL / **DRIFT** / OFF | DRIFT moves the camera slowly around the foe (costs like walking in 3D, smooth on the H700). STILL draws the 3D scene once per battle (almost free). OFF keeps the white field |
| HUD | **CORNERS** / CLASSIC | CORNERS puts the foe's HP box top-left and everything else bottom-right, so the 3D world stays in view. CLASSIC is the Game Boy layout |
| 3D MONS | **ON** / OFF | Pokémon and trainers become puffy 3D models built from their own pictures, standing on the map with a shadow |
| MON MOTION | **ON** / OFF | Idle bob and sway, a lunge on attacks; blinks, shakes, slides and fainting play in 3D |
| MON SPRITES | GAME BOY / **FIRERED** | FIRERED uses the FireRed pictures of Pokémon, trainers and balls, read from your own imported FireRed. Without FireRed imported, the Game Boy pictures are used |
| MOVE EFFECTS | **COLOR** / GAME BOY | COLOR paints the original move animations in their type's colour; GAME BOY keeps them black and white |

<p align="center">
<img src="docs/screenshots/battle-sprites.png" width="90%" alt="The same Route 1 battle twice: left with MON SPRITES GAME BOY, right with FIRERED, both as 3D models in the voxel map">
</p>

<p align="center">
<img src="docs/screenshots/battle-3d.png" width="45%" alt="A battle against a wild Rattata drawn in the 3D voxel map with FireRed sprites, the HP boxes and menus in the corners">
<img src="docs/screenshots/option-3d-battles.png" width="45%" alt="START → OPTION → SV69 3D BATTLES: 3D BATTLE DRIFT, HUD CORNERS, 3D MONS ON, MON MOTION ON">
</p>

## 🧩 Battery and bezel

`mods/gbc_frame` (**Battery and Bezel**) · every game

The **battery level** in the bottom-right corner (green while charging, red at 15% and below), an optional **FPS counter** bottom-left, and an optional **Game Boy Color bezel** around the game screen. In the GBA games the bezel is slot's own AGS-102 (GBA SP) frame, read from slot on your card (`System/bezels/640x480.png`).

**How to open:** **START → OPTION → BATTERY AND BEZEL**, then **LEFT / RIGHT** to switch a row and **B** to go back. The bezel also has a shortcut in the pause menu: short press **MENU → BEZEL**.

| Option | Choices | What it does |
|---|---|---|
| BATTERY LEVEL | **ON** / OFF | Battery percentage bottom-right, on a see-through box |
| FPS COUNTER | ON / **OFF** | Frames per second bottom-left |
| GBC BEZEL | ON / **OFF** | The GBC bezel (AGS-102 in GBA games) around the game screen |

<p align="center">
<img src="docs/screenshots/gbc-frame.png" width="60%" alt="Red inside the GBC bezel, with the battery level bottom-right">
</p>

## 🧩 Fast-forward badge

`mods/speed_badge` (**Fast-Forward Badge**) · every game

Shows **x2, x3, x4, x10…** in the top-right corner whenever the game runs faster than normal (R1 / R2 speed up, L1 / L2 slow down). Hidden at normal speed.

**How to open:** **START → OPTION → FAST-FWD BADGE**, then **LEFT / RIGHT** and **B** to go back.

| Option | Choices | What it does |
|---|---|---|
| BADGE | **ON** / OFF | Show the speed badge, or never show it |

## 🧩 RG35XXSP presets

`mods/my_presets` (**RG35XXSP Presets**) · Game Boy games

Starts every Game Boy game with the settings that play best on the RG35XXSP, so there is nothing to set on the console.

**How to open:** no settings of its own: it sets the game's own OPTION rows below. Change any of them afterwards in **START → OPTION** and your choice is kept for that session. Switch the mod on or off in **START → MODS → RG35XXSP Presets**.

| Game setting | Value | Why |
|---|---|---|
| TILT | 2 (35°) | Level 3 is too much on the small screen |
| PERFORMANCE | HIGH | AUTO picks LOW on handhelds, and only HIGH allows tilt. Runs smoothly on the H700 |
| COLORS (Red/Blue/Yellow) | ADVANCED | Fuller colours |
| VOXEL (if SuperVoxel69 is installed) | MEDIUM, no tilt | Smooth on the H700; the 3D view doesn't use tilt |

## 🔧 GAMES page

`engine/src/shelf/GamesMenu.lua` · opened by the one-press install, by **gen1recomp Tools → Import Games**, and by **A** on the empty shelf

Lists the Pokémon games on your SD card (`Games/GB`, `GBC`, `GBA` and `lovegame/`, files with "pok" in their name) with each one's size and import time. Pick the ones you will play with **A** (**Y** picks all) and press **START**: they import one after the other.

- **Imported games are left alone**: they show greyed as IMPORTED and are never imported twice.
- **A game whose file is gone from the card** loses its cart and its decoded data. Its saves and save states are kept: put the file back and import it again to carry on.
- **Gen 3 games take 6 to 10 minutes each** on the RG35XXSP and use battery: keep the console charging for more than one. Gen 1 and 2 games take seconds.

<p align="center">
<img src="docs/screenshots/games-page.png" width="60%" alt="The GAMES page: nine Pokémon games found on the card with their generation, size and import time, Red already imported, Gold and FireRed picked">
</p>

## 🔧 Game shelf

`engine/src/shelf/` · a new game picker in slot's style

One big cart per imported game, with battery and clock on top and slot's button bar at the bottom. It opens when you start the gen1recomp cart and every time you quit a game started from it.

- **All 11 games** have their own cart: Game Boy carts in each game's colour, a clear GBC cart for Crystal, clear GBA carts for the GBA games.
- **Box art**: each cart wears its game's US box art as its label. It is downloaded once per game on the console (from [libretro-thumbnails](https://github.com/libretro-thumbnails)), never shipped in this pack. Until then the cart shows the game's name.
- **Original layout**: SELECT opens the official gen1recomp launcher, unchanged (importing ROMs, mods, settings, online). **L2 + R2** brings you back to the shelf.

The official launcher may not be changed or shared (its licence, term 2), so the shelf is a separate launcher written from scratch, as that licence asks of forks.

## 🔧 Game carts

`engine/src/shelf/SlotCarts.lua` · a cart per game on slot_modded's Ports shelf

Every imported game also gets its own cart on slot_modded's Ports shelf, next to the gen1recomp cart: **Pokemon Red G1R**, **Pokemon Gold G1R** and so on, labelled with the game's real cart label. It starts straight into that game, with no game shelf in between, and quitting goes back to slot's game list.

- **Made by the game shelf**: each time it opens, it writes a small `Pokemon <Game> G1R.sh` script beside `Gen1recomp.sh` and a `gen1recomp_<game>.port.json` in the `gen1recomp` folder. All carts share the same `gen1recomp` folder, saves and mods.
- **New carts show at once** after an import from the one-press install or **gen1recomp Tools**. After an import started from the game shelf, quit and restart the console: slot reads the Ports folder when it starts.
- **Label**: the real cart label, the same picture slot puts on its own carts, downloaded by the game shelf from slot's art server. A game without its label yet gets it at a later start, once the label is there.
- **Real cart look**: with slot_modded **v1.16.2-mod.4.0** or newer, each cart looks like the real one: Game Boy carts in each game's colour for Red, Blue, Yellow, Gold and Silver, a glitter Game Boy Color cart for Crystal, clear GBA carts for the GBA games. Older slot_modded shows them as GBA carts.
- **Removed by itself**: a game that is no longer imported loses its cart. Only carts made by the game shelf are removed, never your own scripts.

## 🔧 Pause menu and button cheat sheet

`engine/src/shelf/PauseMenu.lua`, `CheatSheet.lua` · a short press of **MENU** in any game

| Row | What it does |
|---|---|
| RESUME | Back to the game |
| SAVE STATE / LOAD STATE | The save-state slot list (needs the Save states mod) |
| BEZEL: ON / OFF | Turns the bezel of [Battery and bezel](#-battery-and-bezel) on or off |
| BUTTON CHEAT SHEET | Every button for gen1recomp, this menu, the shelf, and slot's screen and sound shortcuts, in slot_modded's layout |
| QUIT TO GAMELIST | Saves a state in AUTO first, then quits (asks to press A again) |

Holding MENU still quits straight away, after saving to AUTO.

<p align="center">
<img src="docs/screenshots/pause-menu.png" width="45%" alt="The pause menu over a paused game">
<img src="docs/screenshots/cheat-sheet.png" width="45%" alt="The button cheat sheet, IN GAME page">
</p>

## 🔧 Mod sections in OPTION

`engine/src/shelf/ModSection.lua` · every game

Gives each mod with settings its own section at the bottom of **START → OPTION**, like the game's own BATTLE OPTIONS or EXTRAS: **SV69 3D BATTLES**, **BATTERY AND BEZEL** and **FAST-FWD BADGE**. Press **A** on a section to open it, **LEFT / RIGHT** to change a row, **B** to go back. A change applies at once and is saved, exactly as if it was made in START → MODS. In Gold/Silver/Crystal the sections sit just above CANCEL.

<p align="center">
<img src="docs/screenshots/option-sections.png" width="60%" alt="START → OPTION with the SV69 3D BATTLES, FAST-FWD BADGE and BATTERY AND BEZEL sections">
</p>

## 🔧 Quick resume

`engine/src/shelf/QuickResume.lua` · every game

A game with a save skips its intro, title screen and CONTINUE menu and goes **straight into the world**. When a save state is newer than the save, you start right there. To see the title screen (NEW GAME, OPTION), press A on the shelf, then **hold B** while the game loads.

## 🔧 Screenshots

`engine/src/shelf/Screenshot.lua` · **SELECT + X** in any game

Saves a picture of the whole screen, exactly as you see it, next to slot's own screenshots in `Screenshots/PORTS/Gen1recomp/` on the card, named by date and time like slot's. slot doesn't show them in its menu: they are plain PNG files. A short "SCREENSHOT SAVED" shows at the top (it isn't in the picture).

## 🔧 Voxel defaults

`engine/src/shelf/VoxelDefaults.lua` · only with SuperVoxel69 installed

On a fresh install SuperVoxel69 would start at HIGH, which is too heavy for the H700. This sets it to **MEDIUM** (75% render scale, sky water) for the Game Boy games and FireRed/LeafGreen, and keeps it off for Ruby, Sapphire and Emerald, which are not tested on the RG35XXSP. Anything you change in VOXEL SETTINGS is kept.

It also lets SuperVoxel69 0.1.13 skip its full 3D cache check at each start, so games open faster.

## 🎮 A/B button fix

`console/Gen1recomp.sh`

slot gives ports a button map by position (Xbox style), which swaps A and B in gen1recomp. The launch script swaps them back when it runs under slot, so every button does what its label says.

## 🎮 Wi-Fi on demand

`console/gen1recomp/shelf_wifi.sh`

slot turns Wi-Fi off while a port runs. When a cart still needs its box art, the shelf turns Wi-Fi on with slot's own script and your saved network, downloads the art, and turns Wi-Fi off again.

## 🎮 Updater off

`console/Gen1recomp.sh`

gen1recomp's in-app updater is turned off, so an official update can't overwrite this pack. A new pack release comes for each new official version.

## 🎮 Ports shelf cart

`console/gen1recomp/port.json`, `cover.png`, `screenshot.png`

gen1recomp's cart on slot_modded's Ports shelf gets its own label, title and loading picture.

# Install

## One-press install

You need an RG35XXSP running **slot_modded v1.16.2-mod.5.0 or newer** (it has the **Get gen1recomp** cart), Wi-Fi set up in slot, and your own US game files anywhere in the card's `Games/GB`, `Games/GBC` or `Games/GBA` folders, with "Pokemon" in their name.

0. On the original slot or an older slot_modded? Install slot_modded first: download `slot-<version>-h700.zip` from its [latest release](https://github.com/marghost/slot_modded/releases/latest) and follow its [update steps](https://github.com/marghost/slot_modded#update-from-an-older-slot-or-slot_modded) (about 2 minutes on a computer; games, saves and settings stay).
1. Go to the **Ports** shelf (L1 / R1) and press **A** on **Get gen1recomp**.
2. Press **Y** to add the [quality-of-life mods](#optional-quality-of-life-mods) if you want them (**X** shows what they do), then **A** to install. slot downloads the official gen1recomp 0.4.20 and SuperVoxel69 from their own release pages and this pack from here, and checks every file before it goes in.
3. gen1recomp opens on its [GAMES page](#-games-page): pick your games with **A** (**Y** picks all) and press **START**.
4. Back on the Ports shelf, each game has its own cart. Press **A** to play. The first start of each game builds its 3D maps once: a few minutes, keep the console plugged in.

Afterwards the cart is **gen1recomp Tools**:

| Row | What it does |
|---|---|
| **Update** | Installs a newer pack. Saves, states, settings, games and mods stay |
| **Import Games** | Opens the GAMES page: imports the games you added to the card, removes the carts of the ones you took off (saves kept) |
| **QoL Mods** | Turns the quality-of-life mods on or off |

## Manual install

You need:

| What | Where to get it |
|---|---|
| An Anbernic RG35XXSP running **slot_modded v1.16.2-mod.3.1 or newer** (the original slot can't run ports because it lacks PortMaster) | [slot_modded install guide](https://github.com/marghost/slot_modded#try-this-fork-on-your-device) |
| Wi-Fi set up in slot | For the ports runtime and the box art |
| The official **gen1recomp 0.4.20** for the RG3**4**XXSP | [`gen1recomp-0.4.20-rg34xxsp-stockos64-mod.zip`](https://github.com/bryanthaboi/gen1recomp/releases/tag/v0.4.20) |
| This pack | `gen1recomp_slot_modded-v0.4.20-mod.2.0.zip` from the [latest release](https://github.com/marghost/gen1recomp_slot_modded/releases/latest) |
| **SuperVoxel69** (3D world, needed by the 3D battles) | Its [release page](https://github.com/bryanthaboi/supervoxel69/releases/latest) |
| Your own US game files | Red, Blue, Yellow (`.gb`), Gold, Silver, Crystal (`.gbc`), FireRed, LeafGreen, Ruby, Sapphire, Emerald (`.gba`). Only the exact US versions import: see [the official list](https://github.com/bryanthaboi/gen1recomp#quick-start) |

The pack's version says which official version it goes on: `v0.4.20-mod.1.0` = official **0.4.20**, pack release **mod.1.0**. Always use a pack made for the official version you install.

#### 1. Get slot_modded's ports ready (on the console)

gen1recomp runs as a PortMaster port, from slot_modded's **Ports** shelf. That shelf and its ports runtime are slot_modded's PortMaster integration: the original slot doesn't have them.

1. Turn on Wi-Fi in slot.
2. Go to the **Ports** shelf (L1 / R1) and press **A** on the **PortMaster** cart. The first time, slot downloads the ports runtime once (~37 MB).
3. Quit PortMaster. You don't install gen1recomp from PortMaster: it isn't in PortMaster's list, so it goes on the card by hand in the next steps.

More about ports in slot_modded: [the Ports wiki page](https://github.com/marghost/slot_modded/wiki/Ports).

#### 2. Copy the official gen1recomp (on a computer)

1. Turn the console off and put slot's SD card in your computer.
2. Unzip `gen1recomp-0.4.20-rg34xxsp-stockos64-mod.zip`. You get `Gen1recomp.sh` and a `gen1recomp` folder.
3. Copy **both** into the card's `Games/PORTS/` folder:

   ```
   Games/PORTS/Gen1recomp.sh
   Games/PORTS/gen1recomp/
   ```

#### 3. Add this pack (on a computer)

1. Unzip `gen1recomp_slot_modded-v0.4.20-mod.2.0.zip`. You get the same two names: `Gen1recomp.sh` and `gen1recomp`.
2. Copy both into `Games/PORTS/` again, and choose **replace** / **merge** when your computer asks.

#### 4. Add your games (on a computer)

Copy your game files into `Games/PORTS/gen1recomp/lovegame/`, for example `Games/PORTS/gen1recomp/lovegame/Pokemon - Red Version.gb`.  *You can also import them from where they are inside your SD Card Rom folders.*

#### 5. Add SuperVoxel69 (on a computer)

[SuperVoxel69](https://github.com/bryanthaboi/supervoxel69) by gen1recomp's author turns the map into a 3D voxel world, and the [3D battles](#-3d-battles) mod needs it to put Red/Blue/Yellow battles in that world. It is a separate mod and **not part of this pack**: get it from its own page.

1. Download its release zip and make the folder `Games/PORTS/gen1recomp/lovegame/mods/supervoxel69/`.
2. Unzip it **inside** that folder (the zip has no folder of its own).
3. Eject the card safely and put it back in the console.

This pack sets it to MEDIUM ([voxel defaults](#-voxel-defaults)). The first start of each game then builds its 3D maps once: a few minutes on the console, keep it plugged in and don't press buttons on that screen (a press pauses it). Without SuperVoxel69 everything else still works: the map stays 2D and battles keep the white field.

#### 6. First start (on the console)

1. Ports shelf → **gen1recomp** cart → **A**.
2. The shelf says **NO GAMES IMPORTED**: press **A** to open the [GAMES page](#-games-page), pick your games and press **START**. (Or press **SELECT** for the original layout, pick the game's tab with L1 / R1, then **Choose ROM**, and **L2 + R2** to come back.)
3. Each imported game has its cart on the shelf. With Wi-Fi saved, its box art arrives by itself.
4. Press **A** to play.
5. Quit and restart the console: each game now also has its own cart on the Ports shelf ([game carts](#-game-carts)).

<p align="center">
<img src="docs/screenshots/shelf-empty.png" width="60%" alt="The empty shelf: NO GAMES IMPORTED, PRESS A TO FIND THE GAMES ON THE SD CARD">
</p>

## Optional: quality-of-life mods

Community mods tested together with this pack on the RG35XXSP (save states, pause menu, 3D battles, screenshots). They are **not part of this pack**: the one-press install downloads them from their own pages when you press **Y**, or get each one by hand. They are for Red/Blue/Yellow.

| Mod | Author | What it adds | Folder |
|---|---|---|---|
| [QoL Toggles](https://github.com/Nexhas28/qol_toggles) | ShaneMcGovernIE | A page of switches: run with **B**, quick nurse, instant text, field moves without an HM slave, auto Cut, TMs that never break and more | `qol_toggles` |
| [Exp Share](https://github.com/Nexhas28/exp_share) | ShaneMcGovernIE | Party-wide EXP with one short line instead of one per Pokémon | `exp_share` |
| [Useful Move Info](https://github.com/Nexhas28/useful-move-info) | ShaneMcGovernIE | **START** on a move in battle: type, power, accuracy, effect (**A** pages through) | `useful_move_info` |
| [Battle Move Info](https://github.com/masterwebx/gen1recomp-battle-move-info) | masterwebx | A **!** after TYPE/ for super effective, **LEFT / RIGHT** for power and accuracy | `MOVE_MATCHUP` |
| [PokéBag+](https://github.com/Code-Grub/pokebag-plus) | Code-Grub | The bag in four pockets (ITEMS, BALLS, KEY ITEMS, TM/HM) with **LEFT / RIGHT**, vanilla look and order, TM/HM move names | `pokebag_plus` |

By hand:

1. Download each mod's release zip.
2. Make the folder `Games/PORTS/gen1recomp/lovegame/mods/<Folder>/` with the name from the table and unzip **inside** it (these zips have no folder of their own). Battle Move Info's zip also holds an older `MOVE_MATCHUP-1.0.6.zip`: delete it.
3. Start Red, Blue or Yellow.

The pack sets them up the first time they run, and anything you change later is kept:

- **QOL TOGGLES**: RUN (HOLD B), QUICK NURSE, AUTO CUT and INSTANT TEXT ON. Its other defaults are kept.
- **EXP SHARE**: GEN 5+.
- All five are switched off in Gold/Silver/Crystal and the GBA games, so they stay to Red/Blue/Yellow. START → MODS turns them back on.

## Update the pack

One-press install: Ports shelf → **gen1recomp Tools** → **Update**. By hand: unzip the new pack and copy it into `Games/PORTS/` again, replacing files. Saves, states, settings, imported games and other mods stay as they are.

## Remove the pack

Copy the official `Gen1recomp.sh` and `gen1recomp` folder over the card's again, replacing files, then delete `Games/PORTS/gen1recomp/lovegame/src/shelf/`, `Games/PORTS/gen1recomp/lovegame/assets/slotshelf/` and the mod folders `quick_state`, `sv69_battle`, `gbc_frame`, `speed_badge` and `my_presets` in `lovegame/mods/`, the `Pokemon <Game> G1R.sh` scripts in `Games/PORTS/` and the `gen1recomp_*.port.json` files in `Games/PORTS/gen1recomp/`. Your saves are kept.

# Buttons

| Where | Button | Action |
|---|---|---|
| GAMES page | A | Pick a game |
| | Y | Pick all |
| | START | Import the picked games |
| | B | Back, nothing changed |
| Shelf | D-pad left / right, L1 / R1 | Browse games |
| | A or START | Play |
| | B | Back to slot |
| | SELECT | Original layout (import games, mods, settings) |
| Game cart (Ports shelf) | A | Straight into that game |
| Original layout | L2 + R2 | Back to the shelf |
| In a game | MENU (short press) | Pause menu |
| | Hold MENU | Save to AUTO and quit |
| | SELECT + R2 / SELECT + L2 | Save / load state |
| | R1 / R2, L1 / L2 | Faster / slower |
| Starting a game | Hold B after pressing A | Title screen instead of quick resume |

slot's own shortcuts keep working in the game: SELECT + D-pad for brightness and blue light, VOL, lid and POWER.

# Troubleshooting

| Problem | What to do |
|---|---|
| The game doesn't start | Read `Games/PORTS/gen1recomp/log.txt` on the card: it holds the last run's messages. Check that `Gen1recomp.sh` and `gen1recomp/` sit side by side in `Games/PORTS/` |
| A and B are swapped | Use the pack's `Gen1recomp.sh`, not the official one (step 3) |
| A game won't import | Only the exact US versions work: compare your file with [the official list](https://github.com/bryanthaboi/gen1recomp#quick-start) |
| No box art | Set up Wi-Fi in slot. The shelf tries again at the next start |
| A game has no cart of its own | Open the gen1recomp cart once (the shelf makes the carts), quit, and restart the console |
| Something broke after an official update | This pack only fits the version in its name. Wait for the matching pack, or reinstall the official 0.4.20 |

# This repo

| Folder | What's in it | Goes to on the card |
|---|---|---|
| `mods/` | The 🧩 mods, one folder each | `Games/PORTS/gen1recomp/lovegame/mods/` |
| `engine/` | The 🔧 engine add-ons, laid out like the game folder | `Games/PORTS/gen1recomp/lovegame/` |
| `console/` | The 🎮 launch script and Ports shelf files | `Games/PORTS/` |
| `tools/` | `make_release.py` builds the release zip, `make_port_boxart.py` draws the cart label and loading pictures | – |
| `docs/` | The screenshots on this page | – |

Changes inside official engine files are marked with `marghost fork` comments.

# Credits and licence

- **This pack's own files** (`mods/`, `engine/src/shelf/`, `engine/assets/slotshelf/boot_splash.png`, `console/` except `Gen1recomp.sh`, `tools/`) are under **GPL-3.0-or-later**. Each code file says so in its first line. The cart label and loading pictures are drawn by `tools/make_port_boxart.py`, no outside art.
- **The official files this pack changes** (`engine/main.lua`, `engine/conf.lua`, `engine/src/core/`, `engine/src/mods/`, and the launch script `console/Gen1recomp.sh`) stay under **gen1recomp's licence**: GPLv3 with additional terms, see [LICENSE.MD](LICENSE.MD). Its credit term applies to the whole pack: the credit at the top of this page, also shown on the shelf, is required by it. Changes in those files are marked `marghost fork`.
- **The official launcher** is proprietary and is **not included or modified** here. You get it from the official package.
- **slot** by Brandon Kowalski (GPLv3): the cart shells, button icons and cart bar in `engine/assets/slotshelf/`. [slot_modded](https://github.com/marghost/slot_modded) runs ports thanks to [slot-pico](https://github.com/keeponjammin/slot-pico) by keeponjammin and [PortMaster](https://portmaster.games).
- **SuperVoxel69** by bryanthaboi: not included. The one-press install downloads it from its own release page.
- **Box art** is never stored here: each console downloads it for its own games from libretro-thumbnails.
- **Open Sans Bold** (`engine/assets/slotshelf/label.ttf`), SIL Open Font License 1.1.

Not affiliated with Nintendo, Game Freak, Creatures, The Pokémon Company or BOIS CLUB GAMES. You need your own legally obtained game files.

# AI disclosure

The code and docs of this pack were written by Claude (Anthropic's AI), directed by marghost, who tested every feature on the RG35XXSP before release. AI-written code can contain mistakes that tests miss. As the GPL says, it comes with no warranty: keep a backup of your saves and SD card.

# Support the original authors

Everything that makes the games work is the original gen1recomp project. If you enjoy it, go and star [gen1recomp](https://github.com/bryanthaboi/gen1recomp) and [slot](https://github.com/slot-cfw/slot). This pack doesn't take donations.
