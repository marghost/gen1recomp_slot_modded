# Quick State

Written for gen1recomp_slot_modded, GPL-3.0-or-later. Every game.

Save states: save the exact moment you're at and come back to it, like an emulator. Your normal in-game SAVE is never touched.

**How to open:** no settings. SELECT + R2 saves and SELECT + L2 loads the slot you used last (F6 / F7 on a keyboard). The pause menu (short press MENU) has SAVE STATE / LOAD STATE with the list of slots. Switch the mod on or off in START → MODS.

| | |
|---|---|
| Slots | 4 slots per game, plus an AUTO slot |
| AUTO slot | Saved by itself when you enter a new place, after each battle and when you quit |
| Battles | Save at the FIGHT / PKMN / PACK / RUN menu, load and try again: every load rolls new dice. Gold/Silver/Crystal and the GBA games keep one battle state until that battle ends |
| On start | After CONTINUE, the newest state loads by itself when it is newer than your save |
| Not allowed | While walking, or with a menu, text or script running: a message says why |

States are kept per playthrough in `mod_storage/<game>/<playthrough>/quick_state/`.
