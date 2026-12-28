# Battery and Bezel

Written for gen1recomp_slot_modded, GPL-3.0-or-later. Every game. (Its folder is still called `gbc_frame`.)

While a game runs:

- the battery level in the bottom-right corner (green while charging, red at 15% and below)
- an FPS counter in the bottom-left corner
- a Game Boy Color bezel around the game screen

The battery and FPS sit on a see-through black box, so they can be read over the game too.

**How to open:** START → OPTION → **BATTERY AND BEZEL**. LEFT / RIGHT switch a row, B goes back. The bezel also has a shortcut in the pause menu: short press MENU → BEZEL. The same rows are in START → MODS → Battery and Bezel. Switch the mod on or off in START → MODS.

| Option | Choices (default in bold) | What it does |
|---|---|---|
| BATTERY LEVEL | **ON** / OFF | Battery percentage bottom-right |
| FPS COUNTER | ON / **OFF** | Frames per second bottom-left |
| GBC BEZEL | ON / **OFF** | The GBC bezel (AGS-102 in GBA games) around the game screen |

In the GBA games (FireRed, LeafGreen, Ruby, Sapphire, Emerald) the bezel is slot's own AGS-102 (Game Boy Advance SP) frame, drawn the way slot shows GBA games: the picture fills the top of the screen and the SP strip sits under it, with the FPS on its left and the battery on its right. That picture is read from slot on the card (`System/bezels/640x480.png`, through `src/shelf/SpFrame.lua`) and never copied, so it is not part of this mod. Without slot the GBA games keep their normal screen.

`img/bezel_gbc.png` is slot's GBC bezel for a 640x480 screen with the game at 3x (`assets/bezel_gbc_integer_4x3.png` in [slot](https://github.com/slot-cfw/slot), GPL-3).
